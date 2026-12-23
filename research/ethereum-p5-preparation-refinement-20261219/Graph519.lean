import Projection518
namespace P519
open P516 P517 P518

-- Complete successful calls on one initially incomplete word, without
-- poisoning or reset. Both event lists and modification order are newest first.
inductive Action where
  | probe (value : Nat) (acq : Bool)
  | load (value : Nat) (acq : Bool)
  | fail (expected value : Nat) (acq : Bool)
  | claim
  | queue
  | fill
  | publish (old : Nat) (rel : Bool)
  | useData
  deriving DecidableEq, Repr

structure Graph where
  owner : Nat
  waiter : Option Nat
  reader : Nat
  mo : List Rmw
  events : Nat → List Action

def beforePublish (q : Option Nat) : Nat := if q.isSome then 5 else 1

def order (w : Nat) : Option Nat → List Rmw
  | none => [⟨w,1,0⟩,⟨w,3,1⟩]
  | some t => [⟨w,5,0⟩,⟨t,1,5⟩,⟨w,3,1⟩]

def mods (u : Nat) : List Action → List Rmw
  | [] => []
  | .claim :: xs => ⟨u,3,1⟩ :: mods u xs
  | .queue :: xs => ⟨u,1,5⟩ :: mods u xs
  | .publish old _ :: xs => ⟨u,old,0⟩ :: mods u xs
  | _ :: xs => mods u xs

-- Unique values in this epoch determine the reads-from source. There is
-- no such shortcut after poison/retry. No clock order across threads is used.
def acquired : Action → Option Nat
  | .probe v true | .load v true | .fail _ v true => some v
  | _ => none

def visibleValue (q : Option Nat) (v : Nat) : Bool :=
  v == 3 || v == 1 || (q.isSome && v == 5) || v == 0

def rankValue : Nat → Nat
  | 3 => 0
  | 1 => 1
  | 5 => 2
  | _ => 3

def lastRead : List Action → Option Nat
  | a :: _ => acquired a
  | [] => none

def internalRead : List Action → Option Nat
  |  .probe _ _ :: _ => none
  | xs => lastRead xs

-- The two outer fast paths either complete or enter the pinned futex loop.
def nextProbe (v : Nat) : List Action → Bool
  | [] => true
  | [.probe old true] => old != 0 && rankValue old <= rankValue v
  | _ => false

def loopEntry (v : Nat) : List Action → Bool
  | [] => true
  | [.probe old true, .probe _ true] => old != 0 && rankValue old <= rankValue v
  | _ => false

-- Each CAS operates on the last local value. A spurious failure can
-- return that same value. A queued thread reloads after a possible wake.
def enabled (g : Graph) (u : Nat) (xs : List Action) : Action → Bool
  | .probe v acq => acq && visibleValue g.waiter v && nextProbe v xs
  | .load v acq => acq && visibleValue g.waiter v &&
      (loopEntry v xs || ((xs.head? == some .queue || internalRead xs == some 5) &&
        rankValue v >= 2))
  | .fail x v acq => acq && (x == 3 || x == 1) && internalRead xs == some x &&
      visibleValue g.waiter v && rankValue v >= rankValue x
  | .claim => internalRead xs == some 3
  | .queue => internalRead xs == some 1
  | .fill => xs.head? == some .claim
  | .publish old rel => rel && xs.head? == some .fill && old == beforePublish g.waiter
  | .useData => if u == g.owner then
        xs.head? == some (.publish (beforePublish g.waiter) true)
      else lastRead xs == some 0

def legal (g : Graph) (u : Nat) : List Action → Bool
  | [] => true
  | a :: xs => legal g u xs && enabled g u xs a

def aligned (g : Graph) (u : Nat) : Bool :=
  legal g u (g.events u) && decide (mods u (g.events u) = thread u g.mo)

def boundary (g : Graph) : Bool :=
  decide (g.mo = order g.owner g.waiter) &&
    g.waiter != some g.owner && g.reader != g.owner &&
    (g.events g.owner).head? == some .useData &&
    (g.events g.reader).head? == some .useData

def Valid (g : Graph) := boundary g = true ∧ ∀ u, aligned g u = true

-- Occurrence indices count backwards in the named thread.
abbrev Node := Nat × Nat
def atNode (g : Graph) (n : Node) := (g.events n.1)[n.2]?
def SB (g : Graph) (a b : Node) :=
  a.1 = b.1 ∧ b.2 < a.2 ∧ (atNode g a).isSome ∧ (atNode g b).isSome

def SW (g : Graph) (a b : Node) :=
  ∃ old e, g.mo[0]? = some ⟨a.1,old,0⟩ ∧
    atNode g a = some (.publish old true) ∧ atNode g b = some e ∧ acquired e = some 0

inductive HB (g : Graph) : Node → Node → Prop where
  | sb {a b} : SB g a b → HB g a b
  | sw {a b} : SW g a b → HB g a b
  | trans {a b c} : HB g a b → HB g b c → HB g a c

def Published (g : Graph) :=
  atNode g (g.owner,2) = some .fill ∧
  atNode g (g.reader,0) = some .useData ∧
  SW g (g.owner,1) (g.reader,1) ∧ HB g (g.owner,2) (g.reader,0)

theorem ordered (w : Nat) (q : Option Nat) : predecessor (order w q) := by
  cases q <;> simp [order,predecessor,current]

theorem localOrder (w : Nat) (q : Option Nat) (diff : q ≠ some w) :
    LocalOK (order w q) := by
  intro u
  cases q with
  | none =>
    by_cases h : w = u <;> simp [thread,order,h,runThread]
  | some t =>
    have ne : t ≠ w := fun e => diff (congrArg some e)
    by_cases h : w = u
    · subst u
      simp [thread,order,ne,runThread]
    · by_cases k : t = u <;> simp [thread,order,h,k,runThread]

theorem shape {g : Graph} (v : Valid g) :
    g.mo = order g.owner g.waiter ∧ g.waiter ≠ some g.owner ∧ g.reader ≠ g.owner ∧
    (g.events g.owner).head? = some .useData ∧
    (g.events g.reader).head? = some .useData := by
  have b := v.1
  simp [boundary] at b
  exact ⟨b.1.1.1.1,b.1.1.1.2,b.1.1.2,b.1.2,b.2⟩

theorem simulateGraph {g : Graph} (v : Valid g) :
    predecessor g.mo ∧ LocalOK g.mo ∧
    (∀ u, mods u (g.events u) = thread u g.mo) ∧
    ∃ p, Runs g.mo.reverse (current g.mo) p := by
  obtain ⟨eq,diff,_⟩ := shape v
  have o : predecessor g.mo := eq.symm ▸ ordered g.owner g.waiter
  have l : LocalOK g.mo := eq.symm ▸ localOrder g.owner g.waiter diff
  obtain ⟨p,run,_⟩ := derive (projectMO o l).1
  refine ⟨o,l,?_,p,run⟩
  intro u
  have h := v.2 u
  simp [aligned] at h
  exact h.2

theorem endpoints {g : Graph} (v : Valid g) :
    (∃ tail, g.events g.owner =
      .useData :: .publish (beforePublish g.waiter) true :: .fill :: tail) ∧
    (∃ e tail, g.events g.reader = .useData :: e :: tail ∧ acquired e = some 0) := by
  obtain ⟨_,_,diff,hw,hr⟩ := shape v
  constructor
  · have h := (Bool.and_eq_true_iff.mp (v.2 g.owner)).1
    cases a : g.events g.owner with
    | nil => simp [a] at hw
    | cons access xs =>
      simp [a] at hw
      subst access
      rw [a,legal] at h
      have pub := (Bool.and_eq_true_iff.mp h).2
      simp [enabled] at pub
      cases xs with
      | nil => simp at pub
      | cons e ys =>
        simp at pub
        subst e
        have prev := (Bool.and_eq_true_iff.mp h).1
        rw [legal] at prev
        have fill := (Bool.and_eq_true_iff.mp prev).2
        simp [enabled] at fill
        cases ys with
        | nil => simp at fill
        | cons f tail =>
          simp at fill
          subst f
          exact ⟨tail,rfl⟩
  · have h := (Bool.and_eq_true_iff.mp (v.2 g.reader)).1
    cases a : g.events g.reader with
    | nil => simp [a] at hr
    | cons access xs =>
      simp [a] at hr
      subst access
      rw [a,legal] at h
      have read := (Bool.and_eq_true_iff.mp h).2
      simp [enabled,diff] at read
      cases xs with
      | nil => simp [lastRead] at read
      | cons e tail => exact ⟨e,tail,rfl,read⟩

theorem sync {g : Graph} (v : Valid g) : Published g := by
  obtain ⟨⟨xs,w⟩,e,ys,r,acq⟩ := endpoints v
  have mo : g.mo[0]? = some ⟨g.owner,beforePublish g.waiter,0⟩ := by
    rw [(shape v).1]
    cases g.waiter <;> rfl
  have sw : SW g (g.owner,1) (g.reader,1) :=
    ⟨_,e,mo,by simp [atNode,w],by simp [atNode,r],acq⟩
  refine ⟨by simp [atNode,w],by simp [atNode,r],sw,?_⟩
  exact .trans (.sb (show SB g (g.owner,2) (g.owner,1) by simp [SB,atNode,w]))
    (.trans (.sw sw) (.sb (by simp [SB,atNode,r])))

#print axioms ordered
#print axioms localOrder
#print axioms shape
#print axioms simulateGraph
#print axioms endpoints
#print axioms sync
end P519
