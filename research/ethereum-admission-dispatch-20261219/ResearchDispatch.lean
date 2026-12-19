import ResearchShape

namespace LeanVM.Arithmetization.Research

/-!
An instruction-block contract for the opcode-dispatch prefix of the original
Rust row closure.  This file proves the arithmetic part shared by the two
pinned compiler profiles.  The companion native checker binds the contract's
profile, instruction order, reject branches, bound and table offsets to exact
linked bytes.

`scanResult` is the architectural postcondition used for a successful BSF or
TZCNT on a one-hot input.  This module does not contain a full x86-64 ISA
semantics; that missing refinement is stated explicitly in the evidence
ledger.
-/

inductive NativeProfile where
  | x86_64
  | haswell
deriving DecidableEq, Repr

/-- Arithmetic acceptance predicate implemented by the profile-specific
power-of-two instruction block. -/
def opcodePower : NativeProfile → BitVec 64 → Prop
  | .x86_64, x => baselinePower x
  | .haswell, x => haswellPower x

/-- Both compiler profiles accept exactly the nonzero powers of two. -/
theorem opcodePower_iff (profile : NativeProfile) (x : BitVec 64) :
    opcodePower profile x ↔ Nat.isPowerOfTwo x.toNat := by
  cases profile with
  | x86_64 => exact baselinePower_iff x
  | haswell => exact haswellPower_iff x

/-- Architectural value postcondition for BSF/TZCNT on a one-hot 64-bit word.
The exponent is also the opcode index. -/
def scanResult (x : BitVec 64) (index : Nat) : Prop :=
  index < 64 ∧ x.toNat = 2 ^ index

/-- A word satisfying the scan postcondition is nonzero, discharging the
only value-level semantic difference relevant to BSF versus TZCNT. -/
theorem scanResult_nonzero {x : BitVec 64} {index : Nat}
    (h : scanResult x index) : x ≠ 0#64 := by
  intro hx
  have hx0 : x.toNat = 0 := by rw [hx]; rfl
  have hp : 0 < (2 : Nat) ^ index := by positivity
  have hz : 0 = (2 : Nat) ^ index := hx0.symm.trans h.2
  omega

/-- The successful scan result is unique. -/
theorem scanResult_unique {x : BitVec 64} {i j : Nat}
    (hi : scanResult x i) (hj : scanResult x j) : i = j := by
  have hp : (2 : Nat) ^ i = 2 ^ j := hi.2.symm.trans hj.2
  have hij : i ≤ j :=
    (Nat.pow_le_pow_iff_right (by decide : 1 < 2)).mp (Nat.le_of_eq hp)
  have hji : j ≤ i :=
    (Nat.pow_le_pow_iff_right (by decide : 1 < 2)).mp (Nat.le_of_eq hp.symm)
  omega

/-- Accepted state at the indirect-jump boundary: the profile-specific gate
accepted, the scan returned `index`, and the unsigned `index <= 5` branch
accepted. -/
def dispatchPrefix (profile : NativeProfile) (x : BitVec 64)
    (index : Nat) : Prop :=
  opcodePower profile x ∧ scanResult x index ∧ index ≤ 5

/-- Complete arithmetic characterization of the accepted dispatch prefix. -/
theorem dispatchPrefix_iff (profile : NativeProfile) (x : BitVec 64)
    (index : Nat) :
    dispatchPrefix profile x index ↔ scanResult x index ∧ index ≤ 5 := by
  constructor
  · rintro ⟨_, hscan, hbound⟩
    exact ⟨hscan, hbound⟩
  · rintro ⟨hscan, hbound⟩
    refine ⟨(opcodePower_iff profile x).mpr ?_, hscan, hbound⟩
    exact ⟨index, hscan.2⟩

/-- Baseline and Haswell dispatch prefixes select the same opcode index for
every input word. -/
theorem dispatchProfiles_equivalent (x : BitVec 64) (index : Nat) :
    dispatchPrefix .x86_64 x index ↔ dispatchPrefix .haswell x index := by
  rw [dispatchPrefix_iff, dispatchPrefix_iff]

/-- Exact linked row-closure target offset for each admitted opcode index. -/
def dispatchTarget : NativeProfile → Nat → Option Nat
  | .x86_64, 0 => some 0xbb
  | .x86_64, 1 => some 0xbb
  | .x86_64, 2 => some 0x1ac
  | .x86_64, 3 => some 0x36b
  | .x86_64, 4 => some 0xbb
  | .x86_64, 5 => some 0x290
  | .haswell, 0 => some 0xb7
  | .haswell, 1 => some 0xb7
  | .haswell, 2 => some 0x1a8
  | .haswell, 3 => some 0x312
  | .haswell, 4 => some 0xb7
  | .haswell, 5 => some 0x28c
  | _, _ => none

/-- Every state admitted by the prefix has a defined table target. -/
theorem dispatchTarget_defined {profile : NativeProfile} {x : BitVec 64}
    {index : Nat} (h : dispatchPrefix profile x index) :
    ∃ offset, dispatchTarget profile index = some offset := by
  have hbound : index ≤ 5 := h.2.2
  interval_cases index <;> cases profile <;> simp [dispatchTarget]

/-- Kernel-checked copy of the exact profile-specific jump-table map. -/
theorem dispatchTarget_table :
    ([dispatchTarget .x86_64 0, dispatchTarget .x86_64 1,
      dispatchTarget .x86_64 2, dispatchTarget .x86_64 3,
      dispatchTarget .x86_64 4, dispatchTarget .x86_64 5] =
      [some 0xbb, some 0xbb, some 0x1ac, some 0x36b,
       some 0xbb, some 0x290]) ∧
    ([dispatchTarget .haswell 0, dispatchTarget .haswell 1,
      dispatchTarget .haswell 2, dispatchTarget .haswell 3,
      dispatchTarget .haswell 4, dispatchTarget .haswell 5] =
      [some 0xb7, some 0xb7, some 0x1a8, some 0x312,
       some 0xb7, some 0x28c]) := by
  decide +kernel

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.opcodePower_iff
#print axioms LeanVM.Arithmetization.Research.scanResult_nonzero
#print axioms LeanVM.Arithmetization.Research.scanResult_unique
#print axioms LeanVM.Arithmetization.Research.dispatchPrefix_iff
#print axioms LeanVM.Arithmetization.Research.dispatchProfiles_equivalent
#print axioms LeanVM.Arithmetization.Research.dispatchTarget_defined
#print axioms LeanVM.Arithmetization.Research.dispatchTarget_table
