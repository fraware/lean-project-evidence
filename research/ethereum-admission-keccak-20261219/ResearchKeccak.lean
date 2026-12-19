import ResearchHandler
import ResearchAdmission

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters

/-!
Compiler-idiom characterization for the inlined KECCAK guard in the original
admission row closure. Baseline rustc uses software population counting; the
pinned Haswell profile emits POPCNT. Both also use immediate BT/ADC to include
bit 4 and explicit checks for the two incompatible flag combinations.

A kernel-checked low-13-bit enumeration and a universal high-bit rejection
argument establish correspondence to the upstream formal KECCAK decoder.
The native checker independently pins the exact compiler instruction windows;
no full ISA-refinement theorem is asserted.
-/

/-- Mathematical transcription of the actual inlined instruction blocks:
  - n^5 & 5 is nonzero iff bits 0 and 2 are not both set;
  - n & 10 differs from 2 iff bit 1 does not occur without bit 3;
  - the high bits 13..63 are zero;
  - POPCNT(n>>5), bit 3, and bit 4 contribute exactly one mode.
The baseline's SWAR instructions calculate the same population count, a
separate machine-code correspondence obligation. -/
def inlineKeccakFlag (w : K) : Bool :=
  let n := w.lane.toNat
  decide (((n ^^^ 5) &&& 5) ≠ 0) &&
  decide ((n &&& 10) ≠ 2) &&
  decide (n < 8192) &&
  decide (
    (BitVec.ofNat 64 (n / 32)).cpop.toNat +
      bitNat (wordBit n 3) + bitNat (wordBit n 4) = 1)

/-- The finite 13-bit source domain, divided into small independent shards,
discharges the popcount/bit-mask identity by Lean-kernel evaluation. -/
private theorem inlineKeccak_low (lo : Fin 32) :
    ∀ hi : Fin 256,
      inlineKeccakFlag (K.ofBits (lo.val + 32 * hi.val)) =
        flagModel (lo.val + 32 * hi.val) := by
  fin_cases lo <;> decide +kernel

/-- All 64-bit flag words, including every high-bit rejection case. -/
theorem inlineKeccakFlag_eq_model (w : K) :
    inlineKeccakFlag w = flagModel w.lane.toNat := by
  by_cases h : w.lane.toNat < 8192
  · let lo : Fin 32 := ⟨w.lane.toNat % 32, Nat.mod_lt _ (by decide)⟩
    let hi : Fin 256 := ⟨w.lane.toNat / 32, by omega⟩
    have hn : lo.val + 32 * hi.val = w.lane.toNat := by
      dsimp [lo, hi]
      omega
    have hw : K.ofBits w.lane.toNat = w := by
      cases w
      simp [K.ofBits]
    simpa only [hn, hw] using inlineKeccak_low lo hi
  · simp [inlineKeccakFlag, flagModel, h]

/-- Inline model includes the shared final slot-15 zero check. -/
def inlineKeccakEntry (v : Vector K 13) : Bool :=
  inlineKeccakFlag v[11] && decide (v[12] = 0)

/-- The modeled native KECCAK gate is the exact formal opcode guard. -/
theorem inlineKeccakEntry_eq_guard (v : Vector K 13)
    (h : opcode? v[0] = some .keccak) :
    inlineKeccakEntry v = entryGuard v := by
  simp only [inlineKeccakEntry, inlineKeccakFlag_eq_model]
  simp [entryGuard, h]

/-- Conditional native-model equivalence to the upstream formal decoder. -/
theorem inlineKeccakEntry_eq_decoder (v : Vector K 13)
    (h : opcode? v[0] = some .keccak) :
    inlineKeccakEntry v = (decode v).isSome := by
  rw [inlineKeccakEntry_eq_guard v h, entryGuard_eq_decode]

/-- The KECCAK flag word and final slot are inside the maximum supported
16-by-n stacked slice, with exact 64-bit nonwrapping slot indices. -/
theorem keccak_slots_safe {n : BitVec 64}
    (hn : n.toNat ≤ 2 ^ 30) (pc : Fin n.toNat) :
    (slotWord n 14 pc.val).toNat = 14 * n.toNat + pc.val ∧
    (slotWord n 15 pc.val).toNat = 15 * n.toNat + pc.val ∧
    (slotWord n 15 pc.val).toNat < 16 * n.toNat := by
  obtain ⟨h14, _⟩ := slotWord_exact hn (14 : Fin 16) pc
  obtain ⟨h15, hb⟩ := slotWord_exact hn (15 : Fin 16) pc
  exact ⟨h14, h15, hb⟩

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.inlineKeccakFlag_eq_model
#print axioms LeanVM.Arithmetization.Research.inlineKeccakEntry_eq_guard
#print axioms LeanVM.Arithmetization.Research.inlineKeccakEntry_eq_decoder
#print axioms LeanVM.Arithmetization.Research.keccak_slots_safe
