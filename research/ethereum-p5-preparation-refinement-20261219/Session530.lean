import Machine530
namespace Session530
open Translate529 Machine530 P521

-- The model concerns one prepared allocation and one Once word. The
-- successful swap transfers this handle, not a second caller-supplied payload.
structure Handle where
  ticket : Nat
  base : Nat
  size : Nat
  capacity : Nat
  deriving DecidableEq

inductive Command where
  | atomic (stamp thread : Nat) (p : Primitive)
  | finish (stamp thread : Nat) (payload : Handle)
  | ledger (op : Ledger529.Op)

def atom : Command → Option Input
  | .atomic i t p => some (i,t,p)
  | .finish i t _ => some (i,t,.swap 0)
  | .ledger _ => none

def effects : Command → Option Ledger529.Op
  | .ledger op => some op
  | _ => none

-- Only a checked move may generate a successful completion.
def consistent (h : Handle) : Command → Bool
  | .atomic _ _ (.swap 0) => false
  | .finish _ _ payload => payload == h
  | _ => true

structure Request where
  beforeUse : List Command
  reader : Nat
  stamp : Nat
  fromId : Nat
  throughReturn : List Ledger529.Op

def history (r : Request) : List Input :=
  r.beforeUse.filterMap atom ++ [(r.stamp,r.reader,.load r.fromId)]

def ledgerOps (r : Request) := r.beforeUse.filterMap effects ++ r.throughReturn

def allocated (l : Ledger529.Ledger) (p : Nat) :=
  Ledger529.step (Ledger529.step l .reserve) (.publish l.next p)

def handle (l : Ledger529.Ledger) (p n k : Nat) : Handle := ⟨l.next,p,n,k⟩

def ready (s : State) (r : Request) : Prop :=
  ∃ a ∈ s.rows, a.stamp = r.stamp ∧ a.thread = r.reader ∧ a.op = .load ∧ s.val a.rank = 0

def check (l : Ledger529.Ledger) (p n k : Nat) (r : Request) : Option State :=
  if p = 0 ∨ n > k then none else
  if r.beforeUse.all (consistent (handle l p n k)) then
    if (Ledger529.run (allocated l p) (ledgerOps r)).cell l.next = some p then
      match Machine530.run (history r) with
      | none => none
      | some s => if ∃ a ∈ s.rows, a.stamp = r.stamp ∧ a.thread = r.reader ∧
          a.op = .load ∧ s.val a.rank = 0 then some s else none
    else none
  else none

def graph (s : State) := s.rows.map (emit s.val)

def Linked (s : State) (r : Request) :=
  ∃ a ∈ s.rows, a.stamp = r.stamp ∧ a.thread = r.reader ∧ a.op = .load ∧
    ∃ w ∈ graph s, rf w (emit s.val a) ∧ w.dst = 0 ∧ sw w (emit s.val a) ∧
      HB (graph s) w (emit s.val a) ∧ ∀ z ∈ graph s, rf z (emit s.val a) → z = w

def Live (l : Ledger529.Ledger) (p : Nat) (r : Request) :=
  ∀ xs ys, ledgerOps r = xs ++ ys →
    (Ledger529.run (allocated l p) xs).cell l.next = some p

theorem sound {l : Ledger529.Ledger} {p n k : Nat} {r : Request} {s : State}
    (ok : check l p n k r = some s) :
    n ≤ k ∧ Machine530.run (history r) = some s ∧
    (∀ i t h, Command.finish i t h ∈ r.beforeUse → h = handle l p n k) ∧
    Live l p r ∧ Linked s r := by
  unfold check at ok
  split at ok
  · contradiction
  next room =>
    split at ok
    next consistentAll =>
      split at ok
      next endpoint =>
        split at ok
        · contradiction
        next st path =>
          split at ok
          next found =>
            have eq := Option.some.inj ok
            subst st
            refine ⟨by omega,path,?_,?_,?_⟩
            · intro i t h mem
              have hc := List.all_eq_true.mp consistentAll _ mem
              simpa [consistent] using hc
            · intro xs ys cut
              rw [cut] at endpoint
              have start := Ledger529.issue l p
              exact (Ledger529.continuous start.1 start.2 xs ys endpoint).2
            · obtain ⟨a,ma,time,who,op,seen⟩ := found
              obtain ⟨v,_,proto⟩ := Visibility528.projection (Machine530.projection s)
              exact ⟨a,ma,time,who,op,P521.publication (y := emit s.val a) v proto
                (List.mem_map.mpr ⟨a,ma,rfl⟩) seen⟩
          · contradiction
      · contradiction
    · contradiction

def initial : Ledger529.Ledger := ⟨0,fun _ => none,fun _ => false⟩
def test (h : Handle) (endOps : List Ledger529.Op) : Request :=
  ⟨[.atomic 1 5 (.cas 3 1 true 0),.finish 2 5 h],6,3,2,endOps⟩

theorem examples :
    (check initial 8 2 3 (test ⟨0,8,2,3⟩ [])).isSome = true ∧
    (check initial 8 2 3 (test ⟨1,8,2,3⟩ [])).isSome = false ∧
    (check initial 8 2 3 (test ⟨0,8,2,3⟩ [.clear 0,.reserve,.publish 1 8])).isSome = false := by
  decide +kernel

#print axioms sound
#print axioms examples
end Session530
