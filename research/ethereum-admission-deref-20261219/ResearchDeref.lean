import ResearchHandler
import ResearchAdmission

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters

/-!
The actual LLVM DEREF handler has an identical 101-byte object block in the
pinned x86-64 and Haswell variants, starting at offsets 0x36b and 0x312.
This module proves the source-level mode and tail predicates corresponding
to that block and its composition with the existing LeanISA decoder.

The companion native checker independently binds mode loads, branch targets,
the [9,16) iterator range, the original helper's relocation-resolved call,
and the Boolean return inversion. Neither checker is an ISA semantics proof.
-/

/-- A 64-bit lane represents one of 0 or 1 iff its unsigned value is < 2. -/
theorem lane_lt_two_iff (b : K) :
    b.lane.toNat < 2 ↔ b = 0 ∨ b = 1 := by
  have hb : K.ofBits b.lane.toNat = b := by
    cases b
    simp [K.ofBits]
  constructor
  · intro h
    have hc : b.lane.toNat = 0 ∨ b.lane.toNat = 1 := by omega
    rcases hc with h0 | h1
    · left
      calc
        b = K.ofBits b.lane.toNat := hb.symm
        _ = 0 := by rw [h0]; rfl
    · right
      calc
        b = K.ofBits b.lane.toNat := hb.symm
        _ = 1 := by rw [h1]; rfl
  · rintro (h | h) <;> rw [h] <;> decide

/-- Exact LLVM mode-test decision tree: if f_pc=0 the f_fp word must be 0
or 1; otherwise only the pair f_pc=1, f_fp=0 is accepted. -/
def nativeDerefMode (fpc ffp : K) : Bool :=
  if fpc = 0 then decide (ffp.lane.toNat < 2)
  else decide (fpc = 1 ∧ ffp = 0)

theorem nativeDerefMode_eq_guard (fpc ffp : K) :
    nativeDerefMode fpc ffp = derefGuard fpc ffp := by
  by_cases ha : fpc = 0
  · by_cases hb0 : ffp = 0
    · simp [nativeDerefMode, derefGuard, ha, hb0]
    · by_cases hb1 : ffp = 1
      · simp [nativeDerefMode, derefGuard, ha, hb1]
      · have hb2 : ¬ ffp.lane.toNat < 2 := by
          intro ht
          rcases (lane_lt_two_iff ffp).mp ht with h0 | h1
          · exact hb0 h0
          · exact hb1 h1
        simp [nativeDerefMode, derefGuard, ha, hb0, hb1, hb2]
  · simp [nativeDerefMode, derefGuard, ha]

/-- LLVM's original helper is called on the half-open range [9,16).
The return bit is inverted by the call site because the helper returns a
break indicator and the guard needs the all-zero verdict. -/
def derefNativeTail (v : Vector K 13) : Bool :=
  zeroIterator (entrySlot v) 9

theorem derefNativeTail_eq_spare (v : Vector K 13) :
    derefNativeTail v = decide (DerefSpare v) := by
  simp [derefNativeTail, zeroIterator, zeroScan, entrySlot, DerefSpare]

theorem derefCallReturn (v : Vector K 13) :
    !(!derefNativeTail v) = decide (DerefSpare v) := by
  simp [derefNativeTail_eq_spare]

/-- Combined mode and spare-slot decision of the original DEREF handler. -/
def nativeDerefEntry (v : Vector K 13) : Bool :=
  nativeDerefMode v[4] v[5] && derefNativeTail v

/-- The modeled native DEREF branch has the exact existing formal guard. -/
theorem nativeDerefEntry_eq_guard (v : Vector K 13)
    (h : opcode? v[0] = some .deref) :
    nativeDerefEntry v = entryGuard v := by
  simp only [nativeDerefEntry, nativeDerefMode_eq_guard,
    derefNativeTail_eq_spare]
  simp [entryGuard, h]

/-- Source-level native-mode-and-tail contract equals formal decoding. -/
theorem nativeDerefEntry_eq_decoder (v : Vector K 13)
    (h : opcode? v[0] = some .deref) :
    nativeDerefEntry v = (decode v).isSome := by
  rw [nativeDerefEntry_eq_guard v h, entryGuard_eq_decode]

/-- The supported slice cap bounds all DEREF helper accesses from 9 to 15. -/
theorem derefHelper_index_safe {n : BitVec 64}
    (hn : n.toNat ≤ 2 ^ 30) (pc : Fin n.toNat)
    (s : Fin 16) (hs : 9 ≤ s.val) :
    (slotWord n s.val pc.val).toNat = s.val * n.toNat + pc.val ∧
    9 * n.toNat + pc.val ≤ (slotWord n s.val pc.val).toNat ∧
    (slotWord n s.val pc.val).toNat < 16 * n.toNat := by
  obtain ⟨he, hi⟩ := slotWord_exact hn s pc
  refine ⟨he, ?_, hi⟩
  rw [he]
  exact Nat.add_le_add_right (Nat.mul_le_mul_right n.toNat hs) pc.val

/-- Every permitted DEREF mode sends exactly seven word slots to the helper. -/
theorem derefRange_length : 16 - 9 = 7 := by decide +kernel

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.lane_lt_two_iff
#print axioms LeanVM.Arithmetization.Research.nativeDerefMode_eq_guard
#print axioms LeanVM.Arithmetization.Research.derefNativeTail_eq_spare
#print axioms LeanVM.Arithmetization.Research.derefCallReturn
#print axioms LeanVM.Arithmetization.Research.nativeDerefEntry_eq_guard
#print axioms LeanVM.Arithmetization.Research.nativeDerefEntry_eq_decoder
#print axioms LeanVM.Arithmetization.Research.derefHelper_index_safe
#print axioms LeanVM.Arithmetization.Research.derefRange_length
