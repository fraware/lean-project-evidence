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

theorem uniqueKey (key : Event → Nat) {xs : List Event} {a b : Event} (nd : (xs.map key).Nodup)
    (ha : a ∈ xs) (hb : b ∈ xs) (e : key a = key b) : a = b := by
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
  exact uniqueKey finish nd (List.mem_filter.mpr ⟨ha,ra.1⟩)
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

-- The recorder totally orders its logged operations with a single
-- mutex. Collapsing thread labels here encodes just that extra order.
def serialize (a : Event) : Event := { a with tid := 0 }
def locked (xs : List Event) : Bool := localOrder (xs.map serialize)

theorem lockBound (ok : locked g = true) (a : x ∈ g) (b : y ∈ g)
    (earlier : x.tick < y.tick) : finish x ≤ y.src :=
  localLaw (x := serialize x) (y := serialize y) ok (List.mem_map.mpr ⟨x,a,rfl⟩ : serialize x ∈ g.map serialize)
    (List.mem_map.mpr ⟨y,b,rfl⟩ : serialize y ∈ g.map serialize) ⟨rfl,earlier⟩

theorem excludesOlder (a : x ∈ g) (b : y ∈ g)
    (earlier : x.tick < y.tick) (stale : y.src < finish x) : locked g = false := by
  cases h : locked g with
  | false => rfl
  | true => exact False.elim (Nat.not_lt_of_ge (lockBound h a b earlier) stale)

theorem latest (v : valid g = true) (ok : locked g = true) (a : y ∈ g) :
    (∀ z ∈ g, z.tick < y.tick → z.writes = true → finish z ≤ y.src) ∧
    ((y.src = 0 ∧ y.seen = 3) ∨ ∃ w ∈ g, rf w y ∧ w.tick < y.tick) := by
  refine ⟨fun _ h e _ => lockBound ok h a e,?_⟩
  rcases sourced v a with z | ⟨w,hw,r⟩
  · exact .inl z
  refine .inr ⟨w,hw,r,?_⟩
  have e := r.2.1
  rw [finish,ite_eq_left r.1] at e
  have ne : w.tick ≠ y.tick := by
    intro same
    have nd := of_decide_eq_true (Bool.and_eq_true_iff.mp
      (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp v).1).1).2
    have eq := uniqueKey Event.tick nd hw a same
    subst w
    omega
  apply Classical.byContradiction
  intro later
  have bound := lockBound ok a hw (by omega)
  have mid : y.src ≤ finish y := Nat.le_add_right _ _
  omega

-- The pinned operations never modify a complete word. Exclusive reset
-- would require a new epoch. Loads and failed comparisons are allowed.
def noReset (xs : List Event) : Bool :=
  xs.all fun e => !e.writes || !(e.seen == 0)

theorem finalWrite (v : valid g = true) (nr : noReset g = true)
    (hx : x ∈ g) (wx : x.writes = true) (zero : x.dst = 0)
    (hy : y ∈ g) (wy : y.writes = true) : finish y ≤ finish x := by
  apply Classical.byContradiction
  intro later
  have above : finish x ≤ y.src := by
    unfold finish at later ⊢
    rw [ite_eq_left wy] at later
    omega
  have next : ∃ t ∈ g, t.writes = true ∧ t.src = finish x := by
    by_cases eq : y.src = finish x
    · exact ⟨y,hy,wy,eq⟩
    obtain ⟨t,ht,wt,n⟩ := prefixExists v hy (finish x + 1) (by omega) (by omega)
    rw [finish,ite_eq_left wt] at n
    exact ⟨t,ht,wt,by omega⟩
  obtain ⟨t,ht,wt,n⟩ := next
  rcases sourced v ht with bad | ⟨z,hz,r⟩
  · rw [finish,ite_eq_left wx] at n
    omega
  have nd := of_decide_eq_true (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp v).1).2
  have eq : z = x := uniqueKey finish nd (List.mem_filter.mpr ⟨hz,r.1⟩)
    (List.mem_filter.mpr ⟨hx,wx⟩) (r.2.1.trans n)
  subst z
  have seen := r.2.2.symm.trans zero
  have allowed := List.all_eq_true.mp nr t ht
  simp [wt,seen] at allowed

theorem samePublication (v : valid g = true) (nr : noReset g = true)
    (p : protocol g = true) (a : x ∈ g) (b : y ∈ g)
    (i : x.seen = 0) (j : y.seen = 0) :
    x.src = y.src ∧ ∃ w ∈ g, rf w x ∧ rf w y ∧ HB g w x ∧ HB g w y := by
  obtain ⟨u,hu,ru,zu,_,hbu,_⟩ := publication v p a i
  obtain ⟨w,hw,rw',zw,_,hbw,_⟩ := publication v p b j
  have e := Nat.le_antisymm (finalWrite v nr hw rw'.1 zw hu ru.1)
    (finalWrite v nr hu ru.1 zu hw rw'.1)
  have both : rf u y := ⟨ru.1,e.trans rw'.2.1,zu.trans j.symm⟩
  have eq := uniqueRF v hu hw both rw'
  subst w
  exact ⟨ru.2.1.symm.trans both.2.1,u,hu,ru,both,hbu,hbw⟩

namespace Controls
-- Uncontended failure, retry and waiter queue. A fourth thread reads
-- the queued RMW, so the poison release also synchronizes with it.
def claim : Event := ⟨0,1,0,true,true,false,3,1⟩
def poison : Event := ⟨1,1,1,true,false,true,1,2⟩
def retry : Event := ⟨2,2,2,true,true,false,2,1⟩
def queue : Event := ⟨3,3,3,true,false,false,1,5⟩
def waiter : Event := ⟨4,4,4,false,true,false,5,0⟩
def done : Event := ⟨5,2,4,true,false,true,5,0⟩
def reader : Event := ⟨6,5,5,false,true,false,0,0⟩
def path := [claim,poison,retry,queue,waiter,done,reader]
end Controls
open Controls

theorem sequenceExample : valid path = true ∧ HB path poison waiter := by
  refine ⟨by decide +kernel,sequenceHB (w := queue) ?_ ?_ ?_ ?_ rfl rfl⟩
  · decide +kernel
  · decide +kernel
  · exact ⟨rfl,rfl,by decide +kernel⟩
  · exact ⟨rfl,rfl,rfl⟩

theorem missingOrders :
    protocol [{reader with acquire := false}] = false ∧
    protocol [{done with release := false}] = false := by decide +kernel

theorem invalidGraphs :
    valid [claim, {claim with tick := 7}] = false ∧
    valid [claim, retry] = false ∧
    valid [claim, {poison with seen := 3}] = false ∧
    valid [claim, {poison with tick := 0}] = false ∧
    valid [claim, {poison with tick := 2}, {retry with tick := 1, tid := 1}] = false := by
  decide +kernel

end P521
#print axioms P521.localLaw
#print axioms P521.interval
#print axioms P521.coherence
#print axioms P521.exactCheck
#print axioms P521.acyclic
#print axioms P521.sourced
#print axioms P521.uniqueKey
#print axioms P521.uniqueRF
#print axioms P521.publication
#print axioms P521.prefixExists
#print axioms P521.sequenceHB
#print axioms P521.lockBound
#print axioms P521.excludesOlder
#print axioms P521.latest
#print axioms P521.finalWrite
#print axioms P521.samePublication
#print axioms P521.sequenceExample
#print axioms P521.missingOrders
#print axioms P521.invalidGraphs
