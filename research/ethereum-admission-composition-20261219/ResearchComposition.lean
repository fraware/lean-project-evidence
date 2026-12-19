import ResearchByteMemory
import ResearchShape

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics

-- Bounded proof search: all resulting declarations are still kernel checked.
set_option maxHeartbeats 800000

/-!
A *conditional* complete abstract admission theorem: word-address arithmetic,
little-endian byte memory, all slot reads, the outer short-circuit loop, and the
LeanISA image theorem compose into one statement. The modeled guard is not
automatically the compiled Rust function: exact instruction decoding,
relocation, calling convention, row closure and iterator helper semantics
are distinct unresolved machine-code obligations.
-/

/-- Fail closed if any word read is absent, before checking the sixteen slots.
The returned Bool is a model of one completed row-closure invocation. -/
def checkedRow (read : BitVec 64 → Option K)
    (base n : BitVec 64) (pc : Nat) : Bool :=
  decide (∀ s : Fin 16,
    (read (byteAddress base (slotWord n s.val pc))).isSome = true) &&
  rowGuard (Vector.ofFn fun s : Fin 16 =>
    (read (byteAddress base (slotWord n s.val pc))).getD 0)

/-- On a completely mapped well-shaped input the fail-closed read guard
is extensionally equal to canonical decoding of the corresponding row. -/
theorem checkedRow_exact {read : BitVec 64 → Option K}
    {base len : BitVec 64} {words : List K}
    (hs : wordShape len) (hlen : len.toNat = words.length)
    (hm : WordSlice read base words)
    (pc : Fin (len >>> (4 : Nat)).toNat) :
    checkedRow read base (len >>> (4 : Nat)) pc.val =
      rowGuard (rawRows (len >>> (4 : Nat)).toNat words pc) := by
  have he (s : Fin 16) := slot_read hs hlen hm s pc
  have hall : ∀ s : Fin 16,
      (read (byteAddress base
        (slotWord (len >>> (4 : Nat)) s.val pc.val))).isSome = true := by
    intro s
    rw [he s]
    rfl
  have hrow :
      (Vector.ofFn fun s : Fin 16 =>
        (read (byteAddress base
          (slotWord (len >>> (4 : Nat)) s.val pc.val))).getD 0) =
      rawRows (len >>> (4 : Nat)).toNat words pc := by
    refine Vector.ext fun j hj => ?_
    have hj' := he ⟨j,hj⟩
    simp only [Vector.getElem_ofFn, hj', Option.getD_some]
    rfl
  simp [checkedRow, hall, hrow]

/-- Short-circuit outer admission with the observed low-nibble/size guard,
counter increment, and row predicate. A failed shape rejects immediately;
a completed successful scan returns some true. A fuel-shortage is distinct
from rejection, and the fuel is exactly the admitted row count. -/
noncomputable def abstractNativeAdmission (read : BitVec 64 → Option K)
    (base len : BitVec 64) : Option Bool := by
  classical
  exact if baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len then
    rootTail
      (fun pc => checkedRow read base (len >>> (4 : Nat)) pc)
      (len >>> (4 : Nat)).toNat 0
      (len >>> (4 : Nat)).toNat
  else some false

/-- Composition of ALL abstract arithmetic, read, and root-scan obligations,
conditional on an aligned immutable little-endian byte slice. -/
theorem abstractNativeAdmission_iff
    {read : BitVec 64 → Option (BitVec 8)}
    {base len : BitVec 64} {words : List K}
    (hlen : len.toNat = words.length)
    (hm : ByteSlice read base words) :
    abstractNativeAdmission (readLittleEndian read) base len = some true ↔
      ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
  let wordRead := readLittleEndian read
  have hwords : WordSlice wordRead base words := byteSlice_wordSlice hm
  by_cases hs : wordShape len
  · have hnpos : 0 < (len >>> (4 : Nat)).toNat := (shape_bounds hs).1
    have hnative : baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len :=
      (baselineShape_iff len).mpr ((wordShape_iff len).mp hs)
    simp only [abstractNativeAdmission, hnative, true_and, ite_true]
    rw [rootTail_accept_iff _ _ hnpos]
    rw [← wordAdmission_iff hlen hwords]
    constructor
    · intro hall
      refine ⟨hs, ?_⟩
      intro pc
      refine ⟨rawRows (len >>> (4 : Nat)).toNat words pc, ?_, ?_⟩
      · intro s
        exact slot_read hs hlen hwords s pc
      · have h := hall pc.val pc.isLt
        rw [checkedRow_exact hs hlen hwords pc] at h
        exact h
    · rintro ⟨_, hrows⟩ i hi
      let pc : Fin (len >>> (4 : Nat)).toNat := ⟨i,hi⟩
      obtain ⟨row,hmem,hvalid⟩ := hrows pc
      have hrow : row = rawRows (len >>> (4 : Nat)).toNat words pc := by
        refine Vector.ext fun j hj => ?_
        have h1 := (hmem ⟨j,hj⟩).symm
        have h2 := slot_read hs hlen hwords ⟨j,hj⟩ pc
        exact Option.some.inj (h1.trans h2)
      subst row
      rw [checkedRow_exact hs hlen hwords pc]
      exact hvalid
  · have hnot : ¬ ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
      intro hp
      have hwa := (wordAdmission_iff hlen hwords).mpr hp
      exact hs hwa.1
    have hnsh : ¬ (baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len) := by
      intro h
      exact hs ((wordShape_iff len).mpr ((baselineShape_iff len).mp h))
    simp [abstractNativeAdmission, hnsh, hnot]

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.checkedRow_exact
#print axioms LeanVM.Arithmetization.Research.abstractNativeAdmission_iff
