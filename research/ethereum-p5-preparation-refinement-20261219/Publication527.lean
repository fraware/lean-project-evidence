import Caller522
namespace P527
open P520 P521 P522
set_option maxHeartbeats 4000000
set_option maxRecDepth 8192

-- Absolute occurrence numbers count all earlier rows, including non-atomics.
structure Fill where
  tick : Nat
  tid : Nat
  deriving DecidableEq

def marks : List Row → List Fill
  | [] => []
  | r :: rs => if r.op = 4 then ⟨rs.length,r.tid⟩ :: marks rs else marks rs

def Issued (rs : List Row) (t i : Nat) : Prop :=
  ∃ k w, marks rs = [⟨k,t⟩] ∧ w ∈ graph rs ∧ k < w.tick ∧
    w.tid = t ∧ w.writes = true ∧ w.dst = 0 ∧ finish w = i

def Invariant (rs : List Row) : Prop :=
  match phase rs with
  | .empty => marks rs = []
  | .staged t => ∃ k, marks rs = [⟨k,t⟩] ∧ k < rs.length
  | .sealedBy t i => Issued rs t i

theorem survives {w : Event} {rs : List Row} (r : Row)
    (h : w ∈ graph rs) : w ∈ graph (r :: rs) := by
  rw [graph]
  split
  · exact List.mem_cons_of_mem _ h
  · exact h

theorem invariant {d : Bool} {rs : List Row} (ctl : control d rs = true)
    (lin : linear rs = true) : Invariant rs := by
  induction rs with
  | nil => rfl
  | cons r rs ih =>
    rw [linear,Bool.and_eq_true_iff] at lin
    have old := ih (Bool.and_eq_true_iff.mp ctl).1 lin.1
    have ok := lin.2
    unfold Invariant at old ⊢
    rw [phase]
    by_cases f : r.op = 4
    · simp [safeSlot,f] at ok
      rw [ok] at old
      rw [ite_eq_left f]
      exact ⟨rs.length,by simp [marks,f,show marks rs = [] from old],Nat.lt_succ_self _⟩
    rw [ite_eq_right f]
    have same : marks (r :: rs) = marks rs := by simp [marks,f]
    by_cases pub : r.op = 3 ∧ r.dst = 0
    · simp [safeSlot,pub] at ok
      rw [ok] at old
      obtain ⟨k,hk,lt⟩ := old
      obtain ⟨q,hq⟩ := perThread ctl r.tid
      have steps : Steps d (r :: view r.tid rs) q := by simpa [view] using hq
      have wf : wellFormed r = true := by cases steps with | step _ h _ => exact h
      have wr : change r = true := by simp [change,pub.1]
      have atom : atomicRow r = true := by simp [atomicRow,wr]
      rw [wellFormed,ite_eq_left atom,Bool.and_eq_true_iff,ite_eq_left wr] at wf
      rw [ite_eq_left pub]
      refine ⟨k,event rs.length r,same.trans hk,?_,lt,rfl,wr,pub.2,?_⟩
      · rw [graph,ite_eq_left atom]
        exact List.mem_cons_self
      · simp [finish,event,wr,beq_iff_eq.mp wf.2]
    rw [ite_eq_right pub]
    cases e : phase rs with
    | empty =>
      rw [e] at old
      exact same.trans old
    | staged t =>
      rw [e] at old
      obtain ⟨k,h,lt⟩ := old
      exact ⟨k,same.trans h,Nat.lt_succ_of_lt lt⟩
    | sealedBy t i =>
      rw [e] at old
      obtain ⟨k,w,h,mem,rest⟩ := old
      exact ⟨k,w,same.trans h,survives r mem,rest⟩

-- Search the reader's own history. Intervening events on other threads
-- do not force adjacency. A writer returning directly is a separate case.
def reader (tid : Nat) : List Event → Option Event
  | [] => none
  | x :: xs =>
    if x.tid = tid ∧ x.seen = 0 ∧ x.writes = false then some x else reader tid xs

theorem readerSpec {tid : Nat} {xs : List Event} {a : Event}
    (h : reader tid xs = some a) :
    a ∈ xs ∧ a.tid = tid ∧ a.seen = 0 ∧ a.writes = false := by
  induction xs with
  | nil => cases h
  | cons x xs ih =>
    rw [reader] at h
    split at h
    · rename_i ok
      cases h
      exact ⟨List.mem_cons_self,ok⟩
    · exact ⟨List.mem_cons_of_mem _ (ih h).1,(ih h).2⟩

def check (d : Bool) (u : Row) (rs : List Row) : Bool :=
  control d (u :: rs) && valid (graph (u :: rs)) && linear (u :: rs) &&
    u.op == 5 && (reader u.tid (graph rs)).isSome

structure Link (u : Row) (rs : List Row) (k : Nat) (w a : Event) : Prop where
  one : marks (u :: rs) = [⟨k,w.tid⟩]
  before : k < w.tick
  writer : w ∈ graph (u :: rs)
  selected : reader u.tid (graph rs) = some a
  sameThread : a.tid = u.tid
  observed : rf w a
  complete : w.dst = 0
  useId : finish w = u.src
  sync : sw w a
  happens : HB (graph (u :: rs)) w a
  unique : ∀ z ∈ graph (u :: rs), z.writes = true → z.dst = 0 → z = w

theorem derive {u : Row} {rs : List Row} {d : Bool} (h : check d u rs = true) :
    ∃ k w a, Link u rs k w a := by
  simp only [check,Bool.and_eq_true_iff,beq_iff_eq] at h
  obtain ⟨⟨⟨⟨ctl,v⟩,lin⟩,use⟩,someRead⟩ := h
  obtain ⟨a,ha⟩ := Option.isSome_iff_exists.mp someRead
  obtain ⟨ma,ta,zero,_⟩ := readerSpec ha
  obtain ⟨t,hseal,_⟩ := singleOwner lin use
  have inv := invariant ctl lin
  unfold Invariant at inv
  have sealedNow : phase (u :: rs) = .sealedBy t u.src := by simp [phase,use,hseal]
  rw [sealedNow] at inv
  obtain ⟨k,w,hk,mem,lt,tid,wr,dst,id⟩ := inv
  obtain ⟨proto,nr⟩ := laws ctl
  obtain ⟨x,mx,r,z,s,hb,uniq⟩ := publication v proto (survives u ma) zero
  have only : ∀ y ∈ graph (u :: rs), y.writes = true → y.dst = 0 → y = x := by
    intro y my wy zy
    have e := Nat.le_antisymm (finalWrite v nr mx r.1 z my wy)
      (finalWrite v nr my wy zy mx r.1)
    exact uniq y my ⟨wy,e.trans r.2.1,zy.trans zero.symm⟩
  have eq := only w mem wr dst
  subst x
  exact ⟨k,w,a,by rw [tid]; exact hk,lt,mem,ha,ta,r,dst,id,s,hb,only⟩

theorem uniqueLink {u : Row} {rs : List Row} {i j : Nat} {w a z b : Event}
    (h : Link u rs i w a) (g : Link u rs j z b) : i = j ∧ w = z ∧ a = b := by
  have fillsEq := h.one.symm.trans g.one
  have readsEq := h.selected.symm.trans g.selected
  exact ⟨congrArg Fill.tick (List.cons.inj fillsEq).1,
    g.unique w h.writer h.observed.1 h.complete,Option.some.inj readsEq⟩

#print axioms survives
#print axioms invariant
#print axioms readerSpec
#print axioms derive
#print axioms uniqueLink
end P527
