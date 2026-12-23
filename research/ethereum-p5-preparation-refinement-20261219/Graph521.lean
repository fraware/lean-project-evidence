import Std

namespace P521

-- The atomic projection of one word. Every post-initial modification
-- is an RMW. tick identifies an occurrence, not a global memory order.
structure Event where
  tick : Nat
  tid : Nat
  src : Nat
  writes : Bool
  acquire : Bool
  release : Bool
  seen : Nat
  dst : Nat
  deriving DecidableEq

def finish (x : Event) := x.src + (if x.writes then 1 else 0)
def po (x y : Event) : Prop := x.tid = y.tid ∧ x.tick < y.tick
def rf (x y : Event) : Prop := x.writes = true ∧ finish x = y.src ∧ x.dst = y.seen
def mo (x y : Event) : Prop := x.writes = true ∧ y.writes = true ∧ finish x < finish y

-- Every modification following a release is part of its release
-- sequence on this word, because only RMWs can modify it.
def sw (x y : Event) : Prop :=
  x.writes = true ∧ x.release = true ∧ y.acquire = true ∧ finish x ≤ y.src

inductive HB (g : List Event) : Event → Event → Prop where
  | program {x y} : x ∈ g → y ∈ g → po x y → HB g x y
  | sync {x y} : x ∈ g → y ∈ g → sw x y → HB g x y
  | chain {x y z} : HB g x y → HB g y z → HB g x z

def localOrder (g : List Event) : Bool :=
  g.all fun x => g.all fun y =>
    !(x.tid == y.tid && decide (x.tick < y.tick)) || decide (finish x ≤ y.src)

def source (g : List Event) (y : Event) : Bool :=
  if y.src == 0 then y.seen == 3 else
  g.any fun x => x.writes && finish x == y.src && x.dst == y.seen

def valid (g : List Event) : Bool :=
  localOrder g && decide (g.map Event.tick).Nodup &&
  decide (((g.filter Event.writes).map finish).Nodup) && g.all (source g)

variable {g : List Event} {x y : Event}

theorem localLaw (ok : localOrder g = true) (a : x ∈ g) (b : y ∈ g)
    (p : po x y) : finish x ≤ y.src := by
  have t := List.all_eq_true.mp (List.all_eq_true.mp ok x a) y b
  simp [p.1,p.2] at t
  exact t

theorem interval (ok : localOrder g = true) (h : HB g x y) :
    finish x ≤ y.src := by
  induction h with
  | program a b p => exact localLaw ok a b p
  | sync _ _ s => exact s.2.2.2
  | @chain a b c _ _ ab bc =>
    have mid : b.src ≤ finish b := Nat.le_add_right _ _
    exact Nat.le_trans ab (Nat.le_trans mid bc)

-- Each RMW has both a read and a write half.
def Four (g : List Event) : Prop :=
  ∀ a b, HB g a b →
    (a.writes = true → b.writes = true → mo a b) ∧
    (a.writes = true → finish a ≤ b.src) ∧
    (b.writes = true → a.src < finish b) ∧ a.src ≤ b.src

theorem coherence (ok : localOrder g = true) : Four g := by
  intro a b h
  have bound := interval ok h
  have rr : a.src ≤ b.src := Nat.le_trans (Nat.le_add_right _ _) bound
  refine ⟨fun wa wb => ⟨wa,wb,?_⟩,fun _ => bound,fun wb => ?_,rr⟩
  · simp only [finish,wb,ite_true] at *
    omega
  · simp only [finish,wb,ite_true] at *
    omega

theorem exactCheck : localOrder g = true ↔ Four g := by
  refine ⟨coherence,fun h => ?_⟩
  apply List.all_eq_true.mpr
  intro a ha
  apply List.all_eq_true.mpr
  intro b hb
  by_cases p : a.tid = b.tid ∧ a.tick < b.tick
  · have c := h a b (.program ha hb p)
    have le : finish a ≤ b.src := by
      cases w : a.writes with
      | false => simpa [finish,w] using c.2.2.2
      | true => exact c.2.1 w
    simp [le]
  · simp [Bool.or_eq_true]
    grind

theorem acyclic (ok : localOrder g = true) (h : HB g x y) :
    x ≠ y := by
  suffices strict : finish x < y.src ∨ x.writes = true ∨ x.tick < y.tick by
    intro e
    subst y
    have le := interval ok h
    unfold finish at le strict
    split at le <;> simp_all <;> omega
  induction h with
  | program _ _ p => exact .inr (.inr p.2)
  | sync _ _ s => exact .inr (.inl s.1)
  | @chain a b c ab bc ih jh =>
    have left := interval ok ab
    have right := interval ok bc
    unfold finish at right
    by_cases w : b.writes = true
    · rw [ite_eq_left w] at right
      omega
    · rw [ite_eq_right w] at right
      have mid : b.src ≤ finish b := Nat.le_add_right _ _
      rcases ih with l|l|l <;> rcases jh with r|r|r <;> first | contradiction | exact .inr (.inl l) | omega

theorem sourced (v : valid g = true) (a : y ∈ g) :
    (y.src = 0 ∧ y.seen = 3) ∨ ∃ w ∈ g, rf w y := by
  have t := List.all_eq_true.mp (Bool.and_eq_true_iff.mp v).2 y a
  by_cases h : y.src = 0
  · exact .inl ⟨h,by simpa [source,h] using t⟩
  · simp [source,h,List.any_eq_true] at t
    obtain ⟨w,hw,⟨a,b⟩,c⟩ := t
    exact .inr ⟨w,hw,a,b,c⟩

theorem injectiveOn {xs : List Event} {a b : Event} (nd : (xs.map finish).Nodup)
    (ha : a ∈ xs) (hb : b ∈ xs) (e : finish a = finish b) : a = b := by
  induction xs with
  | nil => cases ha
  | cons c cs ih =>
    rw [List.map_cons,List.nodup_cons] at nd
    rcases List.mem_cons.mp ha with rfl | aa <;> rcases List.mem_cons.mp hb with rfl | bb
    · rfl
    · exact False.elim (nd.1 (List.mem_map.mpr ⟨b,bb,e.symm⟩))
    · exact False.elim (nd.1 (List.mem_map.mpr ⟨a,aa,e⟩))
    · exact ih nd.2 aa bb

theorem uniqueRF (v : valid g = true) {a b : Event}
    (ha : a ∈ g) (hb : b ∈ g) (ra : rf a y) (rb : rf b y) : a = b := by
  have nd := of_decide_eq_true (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp v).1).2
  exact injectiveOn nd (List.mem_filter.mpr ⟨ha,ra.1⟩)
    (List.mem_filter.mpr ⟨hb,rb.1⟩) (ra.2.1.trans rb.2.1.symm)

def protocol (g : List Event) : Bool :=
  g.all fun a => (!(a.writes && a.dst == 0) || a.release) &&
    (!(a.seen == 0) || a.acquire)

theorem publication (v : valid g = true) (p : protocol g = true)
    (a : y ∈ g) (done : y.seen = 0) :
    ∃ w ∈ g, rf w y ∧ w.dst = 0 ∧ sw w y ∧ HB g w y ∧
      ∀ z ∈ g, rf z y → z = w := by
  rcases sourced v a with bad | ⟨w,hw,r⟩
  · omega
  have zero := r.2.2.trans done
  have rel := (Bool.and_eq_true_iff.mp (List.all_eq_true.mp p w hw)).1
  have acq := (Bool.and_eq_true_iff.mp (List.all_eq_true.mp p y a)).2
  have s : sw w y := ⟨r.1,by simpa [r.1,zero] using rel,
    by simpa [done] using acq,Nat.le_of_eq r.2.1⟩
  exact ⟨w,hw,r,zero,s,.sync hw a s,fun _ hz rz => uniqueRF v hz hw rz r⟩

theorem prefixExists (v : valid g = true) (a : y ∈ g)
    (k : Nat) (pos : 0 < k) (le : k ≤ y.src) :
    ∃ w ∈ g, w.writes = true ∧ finish w = k := by
  induction n : y.src using Nat.strongRecOn generalizing y with
  | ind n ih =>
    rcases sourced v a with bad | ⟨w,hw,r⟩
    · omega
    by_cases eq : k = y.src
    · exact ⟨w,hw,r.1,r.2.1.trans eq.symm⟩
    have e := r.2.1
    rw [finish,ite_eq_left r.1] at e
    exact ih w.src (by omega) hw (by omega) rfl

theorem sequenceHB {w : Event} (a : x ∈ g) (b : y ∈ g)
    (order : mo x w) (sourceWrite : rf w y)
    (rel : x.release = true) (acq : y.acquire = true) : HB g x y := by
  apply HB.sync a b
  exact ⟨order.1,rel,acq,by rw [← sourceWrite.2.1]; exact Nat.le_of_lt order.2.2⟩

end P521
#print axioms P521.localLaw
#print axioms P521.interval
#print axioms P521.coherence
#print axioms P521.exactCheck
#print axioms P521.acyclic
#print axioms P521.sourced
#print axioms P521.injectiveOn
#print axioms P521.uniqueRF
#print axioms P521.publication
#print axioms P521.prefixExists
#print axioms P521.sequenceHB
