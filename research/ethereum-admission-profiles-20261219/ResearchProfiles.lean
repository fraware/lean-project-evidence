import ResearchFullRows

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics

/-!
The preceding all-six-handler composition uses the baseline XOR power-of-two
shape branch. Here the exact Haswell POPCNT shape branch is also composed.
The result is parameterized by the two pinned original compiler profiles.

This continues to be a source/memory model theorem, NOT an operational
semantics or executable refinement theorem for those machines.
-/

/-- Source-level shape acceptance for either recorded compiler profile. -/
theorem nativeProfileShape_iff (profile : NativeProfile) (len : BitVec 64) :
    (opcodePower profile (len >>> (4 : Nat)) ∧ commonShapeTail len) ↔
      shapeModel len.toNat := by
  cases profile with
  | x86_64 => simpa [opcodePower] using baselineShape_iff len
  | haswell => simpa [opcodePower] using haswellShape_iff len

/-- Full six-handler admission model with profile-specific compiler shape
test. The row traversal and body are the same already proved source model. -/
noncomputable def nativeProfileAdmission (profile : NativeProfile)
    (read : BitVec 64 → Option K) (base len : BitVec 64) : Option Bool := by
  classical
  exact if opcodePower profile (len >>> (4 : Nat)) ∧ commonShapeTail len then
    rootTail
      (fun pc => nativeCheckedRow read base (len >>> (4 : Nat)) pc)
      (len >>> (4 : Nat)).toNat 0
      (len >>> (4 : Nat)).toNat
  else some false

theorem nativeProfileAdmission_eq_allHandlers (profile : NativeProfile)
    (read : BitVec 64 → Option K) (base len : BitVec 64) :
    nativeProfileAdmission profile read base len = allHandlersAdmission read base len := by
  classical
  have hp : (opcodePower profile (len >>> (4 : Nat)) ∧ commonShapeTail len) ↔
      (baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len) :=
    (nativeProfileShape_iff profile len).trans (baselineShape_iff len).symm
  by_cases h : opcodePower profile (len >>> (4 : Nat)) ∧ commonShapeTail len
  · have hb := hp.mp h
    simp [nativeProfileAdmission, allHandlersAdmission, h, hb]
  · have hb : ¬ (baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len) :=
      fun hh => h (hp.mpr hh)
    simp [nativeProfileAdmission, allHandlersAdmission, h, hb]

/-- End-to-end conditional abstract image theorem, including all six handler
models, for both pinned CPU-profile shape predicates. -/
theorem nativeProfileAdmission_iff (profile : NativeProfile)
    {read : BitVec 64 → Option (BitVec 8)}
    {base len : BitVec 64} {words : List K}
    (hlen : len.toNat = words.length)
    (hm : ByteSlice read base words) :
    nativeProfileAdmission profile (readLittleEndian read) base len = some true ↔
      ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
  rw [nativeProfileAdmission_eq_allHandlers]
  exact allHandlersAdmission_iff hlen hm

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.nativeProfileShape_iff
#print axioms LeanVM.Arithmetization.Research.nativeProfileAdmission_eq_allHandlers
#print axioms LeanVM.Arithmetization.Research.nativeProfileAdmission_iff
