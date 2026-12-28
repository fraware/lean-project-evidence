import Observation532
namespace Operational533
open Observation532 Sources531
set_option maxHeartbeats 3000000

-- One futex word. Each scheduled operation supplies a nondeterministic
-- choice of timestamp, never a read value, a write identity or a final order.
structure Request where
  tid : Nat
  kind : Kind
  choice : Nat

abbrev Schedule := Nat → Request
def modifying (p : Schedule) (i : Nat) := changes (p i).kind
def history (p : Schedule) (n : Nat) := (List.range n).filter (modifying p)
def src (p : Schedule) (i : Nat) :=
  match (p i).choice with
  | 0 => none
  | k+1 => (history p i)[k]?

def observe (p : Schedule) (i : Nat) : Obs :=
  ⟨(p i).tid,((src p i).map (fun w => output (p w).kind)).getD 3,(p i).kind⟩

def after (p : Schedule) (i : Nat) :=
  (p i).choice + if modifying p i then 1 else 0

def view (p : Schedule) : Nat → Nat → Nat
  | 0, _ => 0
  | i+1, t => if (p i).tid = t then after p i else view p i t

def enabled (p : Schedule) (i : Nat) : Prop :=
  view p i (p i).tid ≤ (p i).choice ∧ (p i).choice ≤ (history p i).length ∧
  (modifying p i = true → (p i).choice = (history p i).length) ∧
  allowed (observe p i).seen (p i).kind

local instance (n : Nat) (k : Kind) : Decidable (allowed n k) := by
  cases k <;> unfold allowed <;> infer_instance
local instance (p : Schedule) (i : Nat) : Decidable (enabled p i) := by
  unfold enabled
  infer_instance

def run (p : Schedule) (n : Nat) := (List.range n).all fun i => decide (enabled p i)

def project (p : Schedule) (n : Nat) : Input :=
  ⟨List.range n,observe p,src p,history p n,
    fun i j => i < j ∧ j < n ∧ (p i).tid = (p j).tid⟩

variable {p : Schedule} {n i j : Nat}

theorem step (h : run p n = true) (lt : i < n) : enabled p i :=
  of_decide_eq_true (List.all_eq_true.mp h i (List.mem_range.mpr lt))

theorem extend (p : Schedule) (le : i ≤ n) :
    ∃ tail, history p n = history p i ++ tail := by
  induction n, le using Nat.le_induction with
  | base => exact ⟨[],by simp⟩
  | succ k _ ih =>
    obtain ⟨tail,e⟩ := ih
    have eq : history p (k+1) = history p k ++ [k].filter (modifying p) := by
      rw [history,List.range_succ,List.filter_append]; rfl
    exact ⟨tail ++ [k].filter (modifying p),by rw [eq,e,List.append_assoc]⟩

theorem writer (w : modifying p i = true) (lt : i < n) :
    (history p n)[(history p i).length]? = some i := by
  obtain ⟨tail,eq⟩ := extend p lt
  have one : history p (i+1) = history p i ++ [i] := by
    simp [history,List.range_succ,List.filter_append,w]
  rw [eq,one,List.append_assoc,List.getElem?_append_right (by omega)]
  simp

private theorem indexAt (l : List Nat) (k w : Nat) (nd : l.Nodup)
    (e : l[k]? = some w) : l.idxOf w = k := by
  induction l generalizing k with
  | nil => simp at e
  | cons a l ih =>
    rw [List.nodup_cons] at nd
    cases k with
    | zero => simp at e; subst w; simp
    | succ k =>
      simp only [List.getElem?_cons_succ] at e
      have ne : a ≠ w := by
        intro eq
        subst w
        exact nd.1 (List.mem_of_getElem? e)
      simp [List.idxOf_cons,ne,ih k nd.2 e]

theorem unique (p : Schedule) (n : Nat) : (history p n).Nodup :=
  List.nodup_range.filter _

theorem rank (h : run p n = true) (lt : i < n) :
    pos (project p n) (src p i) = (p i).choice := by
  have lim := (step h lt).2.1
  unfold src
  cases e : (p i).choice with
  | zero => rfl
  | succ k =>
    have below : k < (history p i).length := by omega
    let w := (history p i)[k]
    have atK : (history p n)[k]? = some w := by
      obtain ⟨tail,eq⟩ := extend p (Nat.le_of_lt lt)
      rw [eq,List.getElem?_append_left below,List.getElem?_eq_getElem below]
    simp only [List.getElem?_eq_getElem below]
    change (history p n).idxOf w + 1 = k + 1
    rw [indexAt _ _ _ (unique p n) atK]

theorem monotone (h : run p n = true) (le : i ≤ j) (hj : j ≤ n) (t : Nat) :
    view p i t ≤ view p j t := by
  induction j, le using Nat.le_induction with
  | base => exact Nat.le_refl _
  | succ k _ ih =>
    have prev := ih (by omega)
    rw [view p (k+1)]
    split
    · next eq =>
      subst t
      exact Nat.le_trans prev (Nat.le_trans (step h (show k < n by omega)).1
        (Nat.le_add_right _ _))
    · exact prev

theorem ordered (h : run p n = true) (lt : i < j) (hj : j < n)
    (tid : (p i).tid = (p j).tid) : after p i ≤ (p j).choice := by
  have v := monotone h lt (Nat.le_of_lt hj) (p j).tid
  rw [view p (i+1),ite_eq_left tid] at v
  exact Nat.le_trans v (step h hj).1

theorem laws (h : run p n = true) : Laws (project p n) := by
  constructor
  · exact List.nodup_range
  · exact unique p n
  · intro k
    exact List.mem_filter
  · intro k hk w e
    have lt := List.mem_range.mp hk
    change src p k = some w at e
    unfold src at e
    split at e
    · contradiction
    · have mem := List.mem_of_getElem? e
      obtain ⟨tail,eq⟩ := extend p (Nat.le_of_lt lt)
      change w ∈ history p n
      rw [eq]
      exact List.mem_append_left _ mem
  · intro k _
    rfl
  · intro k hk mod
    have lt := List.mem_range.mp hk
    change (history p n)[pos (project p n) (src p k)]? = some k
    rw [rank h lt,(step h lt).2.2.1 mod]
    exact writer mod lt
  · intro k hk
    exact (step h (List.mem_range.mp hk)).2.2.2
  · intro a _ b hb same lt
    exact ⟨lt,List.mem_range.mp hb,same⟩
  · rintro a b ⟨lt,hb,same⟩
    change pos (project p n) (src p a) ≤ pos (project p n) (src p b)
    rw [rank h (Nat.lt_trans lt hb),rank h hb]
    exact Nat.le_trans (Nat.le_add_right _ _) (ordered h lt hb same)
  · rintro a b ⟨lt,hb,same⟩ mod
    have ha := Nat.lt_trans lt hb
    have idx := indexAt _ _ _ (unique p n) (writer mod ha)
    change (history p n).idxOf a + 1 ≤ pos (project p n) (src p b)
    rw [idx,rank h hb,← (step h ha).2.2.1 mod]
    change modifying p a = true at mod
    simpa [after,mod] using ordered h lt hb same

theorem graph (h : run p n = true) :
    let m := Coherence532.model (project p n)
    Visibility528.Execution ((m.events.map (Coherence532.lower m)).map
      (Translate529.emit (Coherence532.value m))) := Observation532.graph (laws h)

-- One failed CAS, two claims on either side of poison, a delayed load,
-- then a completed read. A later rollback and an RMW on a stale tip fail.
def trial (i : Nat) : Request :=
  [⟨1,.cas 3 1 true,0⟩,⟨2,.cas 3 1 false,1⟩,⟨1,.swap 2,1⟩,
   ⟨2,.cas 2 1 true,2⟩,⟨2,.swap 0,3⟩,⟨3,.load,1⟩,⟨3,.load,4⟩].getD i ⟨3,.load,3⟩

theorem controls :
    run trial 7 = true ∧ src trial 5 = some 0 ∧ src trial 6 = some 4 ∧
    run trial 8 = false ∧
    run (fun i => if i = 5 then ⟨3,.swap 2,1⟩ else trial i) 6 = false := by decide +kernel

#print axioms rank
#print axioms ordered
#print axioms laws
#print axioms graph
#print axioms controls
end Operational533
