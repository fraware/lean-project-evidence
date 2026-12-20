import Bridge.NativeVm.Model.Program.Prepare
import Std.Data.TreeMap.Lemmas

/- Ordered-map semantics of the pinned program.rs loop. Natural positions
   represent block-local offsets. No claim about the Rust compiler or allocator. -/
namespace P51
open NativeVm.Model
open Std (TreeMap)

abbrev Groups := TreeMap UInt64 (List Nat)
abbrev Row := UInt64 × Nat

def push (m : Groups) (p : Row) : Groups :=
  if p.1 = 0 then m else m.insert p.1 (m.getD p.1 [] ++ [p.2])

def collect (xs : List UInt64) : Groups := xs.zipIdx.foldl push ∅

theorem lookup_fold (rows : List Row) (m : Groups) (k : UInt64) (hk : k ≠ 0) :
    (rows.foldl push m).getD k [] =
      m.getD k [] ++ (rows.filter (·.1 == k)).map (·.2) := by
  induction rows generalizing m with
  | nil => simp
  | cons p ps ih =>
    rw [List.foldl_cons, ih]
    by_cases h : p.1 = k
    · simp [push, h, hk]
    · by_cases hz : p.1 = 0
      · simp [push, h, hz, Ne.symm hk]
      · simp [push, hz, Std.TreeMap.getD_insert, h]

theorem domain_fold (rows : List Row) (m : Groups) (k : UInt64) :
    k ∈ rows.foldl push m ↔ k ∈ m ∨ (k ≠ 0 ∧ k ∈ rows.map Prod.fst) := by
  induction rows generalizing m with
  | nil => simp
  | cons p ps ih =>
    rw [List.foldl_cons, ih]
    by_cases h : p.1 = 0
    · simp [push, h]; grind
    · simp [push, h, Std.TreeMap.mem_insert]; grind

private theorem unique (xs : List UInt64) : xs.eraseDups.Nodup := by
  cases xs with
  | nil => simp
  | cons k ks =>
    rw [List.eraseDups_cons, List.nodup_cons]
    exact ⟨by simp, unique _⟩
termination_by xs.length
decreasing_by exact Nat.lt_succ_of_le (List.length_filter_le _ _)

def sortedKeys (xs : List UInt64) :=
  (xs.filter (· != 0)).eraseDups.mergeSort (· ≤ ·)

theorem domain (xs : List UInt64) (k : UInt64) :
    k ∈ (collect xs).keys ↔ k ∈ xs ∧ k ≠ 0 := by
  rw [Std.TreeMap.mem_keys, collect, domain_fold]
  simp [List.zipIdx_map_fst, and_comm]

theorem keys_eq (xs : List UInt64) : (collect xs).keys = sortedKeys xs := by
  let le : UInt64 → UInt64 → Bool := fun x y => decide (x ≤ y)
  have ho : (collect xs).keys.Pairwise le := by
    apply Std.TreeMap.ordered_keys.imp
    intro x y h
    simp only [le, decide_eq_true_eq]
    exact UInt64.le_of_lt ((compareOfLessAndEq_eq_lt (x := x) (y := y)).mp h)
  have hs : (sortedKeys xs).Pairwise le := by
    apply List.pairwise_mergeSort
    · simp only [le, decide_eq_true_eq]
      intros; omega
    · simp only [le, Bool.or_eq_true, decide_eq_true_eq]
      intros; omega
  refine List.Perm.eq_of_pairwise ?_ ho hs ?_
  · simp only [le, decide_eq_true_eq]
    intros; omega
  · have hn : (sortedKeys xs).Nodup :=
      (List.mergeSort_perm _ _).symm.nodup (unique _)
    apply (List.perm_ext_iff_of_nodup Std.TreeMap.nodup_keys hn).mpr
    intro k
    rw [domain, sortedKeys, (List.mergeSort_perm _ _).mem_iff]
    simp

def entries (xs : List UInt64) :=
  (sortedKeys xs).map fun k => (k, (xs.zipIdx.filter (·.1 == k)).map (·.2))

theorem grouping (xs : List UInt64) : (collect xs).toList = entries xs := by
  unfold entries
  rw [← keys_eq, ← Std.TreeMap.map_fst_toList_eq_keys, List.map_map]
  symm
  conv => rhs; rw [← List.map_id]
  apply List.map_congr_left
  rintro ⟨k, v⟩ h
  have hm : k ∈ (collect xs).keys := by
    rw [← Std.TreeMap.map_fst_toList_eq_keys]
    exact List.mem_map.mpr ⟨(k, v), h, rfl⟩
  have hk := ((domain xs k).mp hm).2
  have hv : (collect xs).getD k [] = v := by
    rw [Std.TreeMap.getD_eq_getD_getElem?, Std.TreeMap.mem_toList_iff_getElem?_eq_some.mp h]
    rfl
  rw [collect, lookup_fold _ _ _ hk] at hv
  simp at hv
  exact Prod.ext rfl hv

def members (xs : List UInt64) :=
  (collect xs).toList.mergeSort fun a b => a.2.length ≤ b.2.length

theorem members_eq (xs : List UInt64) : members xs = blockMembers xs := by
  rw [members, grouping]
  rfl

end P51
#print axioms P51.lookup_fold
#print axioms P51.domain_fold
#print axioms P51.domain
#print axioms P51.keys_eq
#print axioms P51.grouping
#print axioms P51.members_eq
