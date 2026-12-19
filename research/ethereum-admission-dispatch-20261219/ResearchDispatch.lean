import ResearchShape

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters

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

/-! ## Shared `zero_from` iterator helper

The original row closure calls one 115-byte `Range::all` helper from every
opcode handler.  The helper scans the slot-major indices `s * n + pc`, stops
at the first nonzero word, updates the range cursor, and has one bounds-panic
edge.  The next statements establish its arithmetic and recursive Boolean
contract.  The companion checker pins that control-flow shape to the exact
helper section shared by both CPU profiles.
-/

/-- Pure recursive model of the helper's forward, short-circuit zero scan. -/
def zeroScan (slot : Nat → K) (start : Nat) : Nat → Bool
  | 0 => true
  | Nat.succ count =>
      decide (slot start = 0) && zeroScan slot (start + 1) count

theorem zeroScan_iff (slot : Nat → K) (start count : Nat) :
    zeroScan slot start count = true ↔
      ∀ i : Nat, i < count → slot (start + i) = 0 := by
  induction count generalizing start with
  | zero => simp [zeroScan]
  | succ count ih =>
    rw [zeroScan, Bool.and_eq_true, ih]
    constructor
    · rintro ⟨h0, hrest⟩ i hi
      cases i with
      | zero => simpa using h0
      | succ i =>
        have h := hrest i (by omega)
        simpa [Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using h
    · intro h
      exact ⟨by simpa using h 0 (by omega), fun i hi => by
        simpa [Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using
          h (i + 1) (by omega)⟩

/-- `zero_from(first)` scans exactly the half-open interval `[first,16)`. -/
def zeroIterator (slot : Nat → K) (first : Nat) : Bool :=
  zeroScan slot first (16 - first)

theorem zeroIterator_iff (slot : Nat → K) {first : Nat}
    (hfirst : first ≤ 16) :
    zeroIterator slot first = true ↔
      ∀ s : Nat, first ≤ s → s < 16 → slot s = 0 := by
  rw [zeroIterator, zeroScan_iff]
  constructor
  · intro h s hlow hhigh
    have hi : s - first < 16 - first := by omega
    have hs := h (s - first) hi
    have he : first + (s - first) = s := by omega
    simpa [he] using hs
  · intro h i hi
    exact h (first + i) (by omega) (by omega)

/-- The machine loop's `imul`/`add` index is in range and cannot overflow
under the accepted bytecode cap.  This discharges the helper's bounds-panic
edge at the arithmetic model level. -/
theorem helperIndex_bounds {n pc slot : Nat}
    (hn : n ≤ 2 ^ 30) (hslot : slot < 16) (hpc : pc < n) :
    slot * n + pc < 16 * n ∧ slot * n + pc < 2 ^ 64 := by
  have hlinear : slot * n + pc < 16 * n := by
    calc
      slot * n + pc < slot * n + n := Nat.add_lt_add_left hpc _
      _ = (slot + 1) * n := by rw [Nat.add_mul, Nat.one_mul]
      _ ≤ 16 * n := Nat.mul_le_mul_right _ (by omega)
  have hcap : 16 * n ≤ 16 * 2 ^ 30 := Nat.mul_le_mul_left 16 hn
  have hwide : 16 * 2 ^ 30 < 2 ^ 64 := by norm_num
  have hsmall : slot * n + pc < 16 * 2 ^ 30 := lt_of_lt_of_le hlinear hcap
  exact ⟨hlinear, lt_trans hsmall hwide⟩

/-- The native loop's `add rax,r10` advances the slot-major address by one
column stride. -/
theorem helperIndex_step (n pc slot : Nat) :
    (slot + 1) * n + pc = slot * n + pc + n := by
  rw [Nat.add_mul, Nat.one_mul]
  omega

/-- One nonempty iterator step matches the helper's compare, conditional
early exit, address increment and range-cursor increment. -/
theorem zeroIterator_succ (slot : Nat → K) {first : Nat}
    (hfirst : first < 16) :
    zeroIterator slot first =
      decide (slot first = 0) && zeroIterator slot (first + 1) := by
  change zeroScan slot first (16 - first) =
    decide (slot first = 0) && zeroScan slot (first + 1) (16 - (first + 1))
  have hcount : 16 - first = (16 - (first + 1)) + 1 := by omega
  calc
    zeroScan slot first (16 - first) =
        zeroScan slot first ((16 - (first + 1)) + 1) :=
      congrArg (zeroScan slot first) hcount
    _ = decide (slot first = 0) &&
        zeroScan slot (first + 1) (16 - (first + 1)) := by rfl

theorem zeroIterator_empty (slot : Nat → K) :
    zeroIterator slot 16 = true := by
  rfl

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.opcodePower_iff
#print axioms LeanVM.Arithmetization.Research.scanResult_nonzero
#print axioms LeanVM.Arithmetization.Research.scanResult_unique
#print axioms LeanVM.Arithmetization.Research.dispatchPrefix_iff
#print axioms LeanVM.Arithmetization.Research.dispatchProfiles_equivalent
#print axioms LeanVM.Arithmetization.Research.dispatchTarget_defined
#print axioms LeanVM.Arithmetization.Research.dispatchTarget_table
#print axioms LeanVM.Arithmetization.Research.zeroScan_iff
#print axioms LeanVM.Arithmetization.Research.zeroIterator_iff
#print axioms LeanVM.Arithmetization.Research.helperIndex_bounds
#print axioms LeanVM.Arithmetization.Research.helperIndex_step
#print axioms LeanVM.Arithmetization.Research.zeroIterator_succ
#print axioms LeanVM.Arithmetization.Research.zeroIterator_empty
