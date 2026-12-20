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
    · simp [push, h, Std.TreeMap.getD_insert, compare_eq_iff_eq]
      split <;> simp_all [Std.TreeMap.getD_insert, compare_eq_iff_eq]

theorem domain_fold (rows : List Row) (m : Groups) (k : UInt64) :
    k ∈ rows.foldl push m ↔ k ∈ m ∨ (k ≠ 0 ∧ k ∈ rows.map Prod.fst) := by
  induction rows generalizing m with
  | nil => simp
  | cons p ps ih =>
    rw [List.foldl_cons, ih]
    by_cases h : p.1 = 0
    · simp [push, h]; grind
    · simp [push, h, Std.TreeMap.mem_insert, compare_eq_iff_eq]; grind

end P51
#print axioms P51.lookup_fold
#print axioms P51.domain_fold
