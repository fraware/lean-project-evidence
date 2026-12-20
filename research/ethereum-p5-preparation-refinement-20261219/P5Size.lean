import Bridge.NativeVm.Model.Program.Prepare

namespace P5
open NativeVm.Model

private theorem packed (xs : List Nat) :
    (chunksOf packedPositions xs).length ≤ xs.length := by
  rw [chunksOf]
  split
  · simp
  · have h := packed (xs.drop packedPositions)
    simp only [List.length_drop, packedPositions] at h
    simp only [List.length_cons, packedPositions]
    have : xs ≠ [] := by intro e; subst xs; simp_all
    have := List.length_pos_iff.mpr this
    omega
termination_by xs.length
decreasing_by
  simp only [List.length_drop, packedPositions]
  have : xs ≠ [] := by intro e; subst xs; simp_all
  have := List.length_pos_iff.mpr this
  omega

private abbrev Rows := List (UInt64 × Nat)

private def hits (r : Rows) (ks : List UInt64) :=
  (r.filter fun p => decide (p.1 ∈ ks)).length

private theorem split_hits (r : Rows) (k : UInt64) (ks : List UInt64) :
    (r.filter (·.1 == k)).length + hits r (ks.filter fun x => !(x == k)) =
      hits r (k :: ks) := by
  unfold hits
  induction r with
  | nil => simp
  | cons p r ih =>
    by_cases h : p.1 = k
    · simp [List.filter_cons, h] at * <;> omega
    · by_cases hm : p.1 ∈ ks <;> simp [List.filter_cons, h, hm] at * <;> omega

private def memberRow (r : Rows) (k : UInt64) :=
  (k, (r.filter (·.1 == k)).map (·.2))

private def emit (m : UInt64 × List Nat) :=
  m.1 :: m.2.length.toUInt64 :: (chunksOf packedPositions m.2).map packPositions

private theorem cost (r : Rows) (ks : List UInt64) :
    (ks.eraseDups.flatMap fun k => emit (memberRow r k)).length ≤
      2 * ks.length + hits r ks := by
  cases ks with
  | nil => simp [hits]
  | cons k ks =>
    rw [List.eraseDups_cons, List.flatMap_cons, List.length_append, List.length_cons]
    have ih := cost r (ks.filter fun x => !(x == k))
    have small := List.length_filter_le (fun x => !(x == k)) ks
    have part := split_hits r k ks
    have hp := packed (memberRow r k).2
    have he : (emit (memberRow r k)).length ≤ (r.filter (·.1 == k)).length + 2 := by
      simp only [emit, memberRow, List.length_cons, List.length_map] at hp ⊢
      omega
    omega
termination_by ks.length
decreasing_by
  exact Nat.lt_succ_of_le (List.length_filter_le _ _)

theorem block_bound (xs : List UInt64) : (blockWords xs).length ≤ 1 + 3 * xs.length := by
  let ks := xs.filter (· != 0)
  let vs := ks.eraseDups.mergeSort (· ≤ ·)
  let ms := vs.map (memberRow xs.zipIdx)
  change ((ms.mergeSort fun a b => a.2.length ≤ b.2.length).flatMap emit).length + 1 ≤ _
  rw [((List.mergeSort_perm ms _).flatMap_right emit).length_eq]
  unfold ms
  rw [((List.mergeSort_perm ks.eraseDups (· ≤ ·)).map (memberRow xs.zipIdx) |>.flatMap_right emit).length_eq]
  rw [List.flatMap_map]
  have h := cost xs.zipIdx ks
  have hk : ks.length ≤ xs.length := List.length_filter_le _ _
  have hr : hits xs.zipIdx ks ≤ xs.length := by
    unfold hits
    exact (List.length_filter_le _ _).trans (by simp)
  try simp only [Function.comp_def]
  omega

private theorem blocks (xs : List UInt64) :
    ((chunksOf 8192 xs).flatMap blockWords).length ≤ (xs.length + 8191) / 8192 + 3 * xs.length := by
  rw [chunksOf]
  split
  · simp
  · have ih := blocks (xs.drop 8192)
    have h := block_bound (xs.take 8192)
    have : xs ≠ [] := by intro e; subst xs; simp_all
    have := List.length_pos_iff.mpr this
    simp only [List.flatMap_cons, List.length_append, List.length_drop, List.length_take] at *
    omega
termination_by xs.length
decreasing_by
  simp only [List.length_drop]
  have : xs ≠ [] := by intro e; subst xs; simp_all
  have := List.length_pos_iff.mpr this
  omega

theorem prepared_bound (xs : List UInt64) :
    (prepare xs).length ≤ 5 + (xs.length + 8191) / 8192 + 3 * xs.length := by
  simp only [prepare, List.length_append, Vector.length_toList, List.length_cons, blockLog]
  have h := blocks xs
  change 4 + (((chunksOf 8192 xs).flatMap blockWords).length + 1) ≤ _
  omega

theorem prepared_fits (xs : List UInt64) (h : xs.length ≤ 2 ^ 30) :
    (prepare xs).length < 2 ^ 32 := by
  have := prepared_bound xs
  omega

end P5
#print axioms P5.prepared_bound
#print axioms P5.prepared_fits
