import StableSort

namespace P511
open P52 (Entry freq Stable)
open NativeVm.Model

/-- Raw entries are defined by the input, independently of any map implementation.
    Post-sort entries preserve every payload, frequency order and ascending ties. -/
structure Contract (xs : List UInt64) (raw sorted : List Entry) : Prop where
  bound : xs.length ≤ 8192
  exactRows : raw = P51.entries xs
  permutation : sorted.Perm raw
  increasing : sorted.Pairwise (fun a b => freq a ≤ freq b)
  ties : ∀ n : Nat, (sorted.filter (fun e => freq e == n)).Pairwise
    (fun a b => a.1 < b.1)

def check (xs : List UInt64) (raw ys : List Entry) : Bool :=
  let expected := (P51.collect xs).toList
  decide (xs.length ≤ 8192) && raw == expected &&
    ys == expected.mergeSort (fun a b => decide (freq a ≤ freq b))

theorem check_iff (xs : List UInt64) (raw ys : List Entry) :
    check xs raw ys = true ↔ Contract xs raw ys := by
  simp only [check, Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  have hs := P52.reference_stable freq (P51.collect xs).toList
  constructor
  · rintro ⟨⟨h, rfl⟩, rfl⟩
    exact ⟨h, P51.grouping xs, hs.perm, hs.ordered, P52.ascending_ties xs _ hs⟩
  · intro h
    have hr := h.exactRows.trans (P51.grouping xs).symm
    have hp := h.permutation
    rw [hr] at hp
    have hy := P52.stable_of_order xs ys hp h.increasing h.ties
    exact ⟨⟨h.bound, hr⟩, P52.stable_unique hy hs⟩

#print axioms check_iff
end P511
