import Grouping

/- P5.2. The sort contract is independent of the sorting algorithm. -/
namespace P52
open NativeVm.Model

variable {α : Type}

/-- Every frequency class retains its complete input sequence, including payloads. -/
structure Stable (key : α → Nat) (xs ys : List α) : Prop where
  perm : ys.Perm xs
  ordered : ys.Pairwise (fun a b => key a ≤ key b)
  ties : ∀ n : Nat, ys.filter (fun x => key x == n) = xs.filter (fun x => key x == n)

theorem reference_stable (key : α → Nat) (xs : List α) :
    Stable key xs (xs.mergeSort (fun a b => key a ≤ key b)) := by
  let le : α → α → Bool := fun a b => decide (key a ≤ key b)
  have tr : ∀ a b c, le a b → le b c → le a c := by
    simp only [le, decide_eq_true_eq]
    exact fun _ _ _ => Nat.le_trans
  have tot : ∀ a b, le a b || le b a := by
    simp only [le, Bool.or_eq_true, decide_eq_true_eq]
    exact fun _ _ => Nat.le_total _ _
  refine ⟨List.mergeSort_perm _ _, ?_, ?_⟩
  · simpa only [le, decide_eq_true_eq] using List.pairwise_mergeSort tr tot xs
  · intro n
    induction xs with
    | nil => simp
    | cons a xs ih =>
      obtain ⟨l, r, h, h', lt⟩ := List.mergeSort_cons tr tot a xs
      change (List.mergeSort xs le).filter _ = _ at ih
      change (List.mergeSort (a :: xs) le).filter _ = _
      rw [h'] at ih
      rw [h, List.filter_append, List.filter_cons, List.filter_cons, ← ih, List.filter_append]
      by_cases ha : key a = n
      · have empty : l.filter (fun x => key x == n) = [] := by
          apply List.filter_eq_nil_iff.mpr
          intro b hb
          have hb' := lt b hb
          simp [le, ha] at hb'
          simp only [beq_iff_eq]
          omega
        simp [ha, empty]
      · simp [ha]

private theorem head_le (key : α → Nat) (x : α) (xs : List α)
    (h : (x :: xs).Pairwise (fun a b => key a ≤ key b)) :
    ∀ y ∈ x :: xs, key x ≤ key y := by
  intro y hy
  rcases List.mem_cons.mp hy with rfl | hy
  · exact Nat.le_refl _
  · exact (List.pairwise_cons.mp h).1 _ hy

private theorem unique_aux (key : α → Nat) (xs ys : List α)
    (hp : xs.Perm ys)
    (hx : xs.Pairwise (fun a b => key a ≤ key b))
    (hy : ys.Pairwise (fun a b => key a ≤ key b))
    (hf : ∀ n : Nat, xs.filter (fun a => key a == n) = ys.filter (fun a => key a == n)) :
    xs = ys := by
  induction xs generalizing ys with
  | nil => exact hp.symm.eq_nil.symm
  | cons x xs ih =>
    cases ys with
    | nil => exact hp.eq_nil
    | cons y ys =>
      have he : key x = key y := Nat.le_antisymm
        (head_le key x xs hx y (hp.mem_iff.mpr List.mem_cons_self))
        (head_le key y ys hy x (hp.mem_iff.mp List.mem_cons_self))
      have ht := hf (key y)
      simp [he] at ht
      obtain rfl := ht.1
      congr 1
      refine ih ys hp.cons_inv (List.pairwise_cons.mp hx).2 (List.pairwise_cons.mp hy).2 ?_
      intro n
      have hn := hf n
      by_cases h : key x = n <;> simpa [h] using hn

theorem stable_unique {key : α → Nat} {xs ys zs : List α}
    (hy : Stable key xs ys) (hz : Stable key xs zs) : ys = zs :=
  unique_aux key ys zs (hy.perm.trans hz.perm.symm) hy.ordered hz.ordered
    (fun n => (hy.ties n).trans (hz.ties n).symm)

abbrev Entry := UInt64 × List UInt64
def freq (e : Entry) := e.2.length

/-- Sorting the actual word vectors and then decoding commutes with the reference. -/
theorem sort_eq (xs ys : List Entry) (h : Stable freq xs ys) :
    ys.map P51.decode =
      (xs.map P51.decode).mergeSort (fun a b => a.2.length ≤ b.2.length) := by
  rw [stable_unique h (reference_stable freq xs)]
  apply List.map_mergeSort
  intro a _ b _
  apply Bool.eq_iff_iff.mpr
  simp only [decide_eq_true_eq]
  simp [freq, P51.decode]

theorem block_eq (xs : List UInt64) (h : xs.length ≤ 8192) (ys : List Entry)
    (hs : Stable freq (P51.collect xs).toList ys) :
    ys.map P51.decode = blockMembers xs := by
  rw [sort_eq _ _ hs]
  exact P51.members_eq xs h

def words (sort : List Entry → List Entry) (xs : List UInt64) : List UInt64 :=
  let ms := (sort (P51.collect xs).toList).map P51.decode
  ms.length.toUInt64 :: ms.flatMap fun (k, ps) =>
    k :: ps.length.toUInt64 :: (chunksOf packedPositions ps).map packPositions

def prepared (sort : List Entry → List Entry) (xs : List UInt64) :=
  (fiatShamirIv xs.toArray).toList ++ xs.length.toUInt64 ::
    (chunksOf 8192 xs).flatMap (words sort)

/-- Only the sort contract is used. No assumption of equality to mergeSort. -/
theorem prepared_eq (sort : List Entry → List Entry)
    (hs : ∀ es, Stable freq es (sort es)) (xs : List UInt64) :
    prepared sort xs = prepare xs := by
  have hw : words sort = P51.groupedWords := by
    funext block
    unfold words
    rw [sort_eq _ _ (hs _)]
    rfl
  rw [prepared, hw]
  exact P51.grouped_prepare_eq xs

/-- Every equal-frequency subsequence is strictly ascending by unsigned key. -/
theorem ascending_ties (xs : List UInt64) (ys : List Entry)
    (hs : Stable freq (P51.collect xs).toList ys) (n : Nat) :
    (ys.filter (fun e => freq e == n)).Pairwise (fun a b => a.1 < b.1) := by
  rw [hs.ties n]
  apply List.Pairwise.filter
  have h : (P51.collect xs).keys.Pairwise (fun a b => a < b) := by
    apply Std.TreeMap.ordered_keys.imp
    intro x y hxy
    exact (compareOfLessAndEq_eq_lt (x := x) (y := y)).mp hxy
  rw [← Std.TreeMap.map_fst_toList_eq_keys, List.pairwise_map] at h
  exact h

/-- A second characterization, independent of the sort implementation.
    Equality to the model follows from permutation and two ordering checks. -/
theorem stable_of_order (xs : List UInt64) (ys : List Entry)
    (p : ys.Perm (P51.collect xs).toList)
    (ordered : ys.Pairwise (fun a b => freq a ≤ freq b))
    (ties : ∀ n : Nat, (ys.filter (fun e => freq e == n)).Pairwise
      (fun a b => a.1 < b.1)) :
    Stable freq (P51.collect xs).toList ys := by
  refine ⟨p, ordered, ?_⟩
  intro n
  have hm := ascending_ties xs _ (reference_stable freq (P51.collect xs).toList) n
  rw [(reference_stable freq (P51.collect xs).toList).ties n] at hm
  refine List.Perm.eq_of_pairwise ?_ (ties n) hm (p.filter _)
  intro a b _ _ hab hba
  exact False.elim (UInt64.lt_irrefl _ (UInt64.lt_trans hab hba))

/-- Frequency order and permutation alone allow a wrong tie. -/
theorem unstable_witness :
    ∃ xs ys : List Entry, ys.Perm xs ∧
      ys.Pairwise (fun a b => freq a ≤ freq b) ∧
      ¬ Stable freq xs ys ∧
      ys ≠ xs.mergeSort (fun a b => freq a ≤ freq b) := by
  refine ⟨[(1, [0]), (2, [1])], [(2, [1]), (1, [0])], List.Perm.swap _ _ _, ?_, ?_, ?_⟩
  · simp [freq]
  · intro hs
    have := hs.ties 1
    simp [freq] at this
  · intro h
    have hs := reference_stable freq ([(1, [0]), (2, [1])] : List Entry)
    rw [← h] at hs
    have := hs.ties 1
    simp [freq] at this

end P52
#print axioms P52.reference_stable
#print axioms P52.stable_unique
#print axioms P52.sort_eq
#print axioms P52.block_eq
#print axioms P52.prepared_eq
#print axioms P52.ascending_ties
#print axioms P52.stable_of_order
#print axioms P52.unstable_witness
