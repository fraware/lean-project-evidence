import ResearchDispatch

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters

/-!
Shared opcode-handler contracts against the pinned Rust row closure.

LLVM unrolls the XOR/MUL/JUMP zero_from(7) predicate into nine direct
word comparisons and the SET zero_from(8) predicate into eight comparisons.
Both paths converge at the final slot-15 comparison.  The companion checker
binds these two paths to the exact original object and linked code.

These theorems establish the Boolean model and canonical decoder correspondence.
They do not interpret x86-64 instructions or prove an ISA-level simulation.
-/

/-- Explicit sequence of the nine inline comparisons at slots 7 through 15. -/
def sharedUnrolled (slot : Nat → K) : Bool :=
  decide (slot 7 = 0) && decide (slot 8 = 0) &&
  decide (slot 9 = 0) && decide (slot 10 = 0) &&
  decide (slot 11 = 0) && decide (slot 12 = 0) &&
  decide (slot 13 = 0) && decide (slot 14 = 0) &&
  decide (slot 15 = 0)

/-- Explicit sequence of SET's eight inline comparisons at slots 8 through 15. -/
def setUnrolled (slot : Nat → K) : Bool :=
  decide (slot 8 = 0) && decide (slot 9 = 0) &&
  decide (slot 10 = 0) && decide (slot 11 = 0) &&
  decide (slot 12 = 0) && decide (slot 13 = 0) &&
  decide (slot 14 = 0) && decide (slot 15 = 0)

theorem sharedUnrolled_eq_zeroIterator (slot : Nat → K) :
    sharedUnrolled slot = zeroIterator slot 7 := by
  simp [sharedUnrolled, zeroIterator, zeroScan, Bool.and_assoc]

theorem setUnrolled_eq_zeroIterator (slot : Nat → K) :
    setUnrolled slot = zeroIterator slot 8 := by
  simp [setUnrolled, zeroIterator, zeroScan, Bool.and_assoc]

theorem sharedUnrolled_iff (slot : Nat → K) :
    sharedUnrolled slot = true ↔
      ∀ s : Nat, 7 ≤ s → s < 16 → slot s = 0 := by
  rw [sharedUnrolled_eq_zeroIterator, zeroIterator_iff slot (by decide)]

theorem setUnrolled_iff (slot : Nat → K) :
    setUnrolled slot = true ↔
      ∀ s : Nat, 8 ≤ s → s < 16 → slot s = 0 := by
  rw [setUnrolled_eq_zeroIterator, zeroIterator_iff slot (by decide)]

/-- The compiler's direct load index in the original 13-coordinate bus
entry, with absolute stacked-row slot numbers 7 through 15. The default
value is irrelevant because the inlined handlers read only these nine slots. -/
def entrySlot (v : Vector K 13) : Nat → K
  | 7 => v[4]
  | 8 => v[5]
  | 9 => v[6]
  | 10 => v[7]
  | 11 => v[8]
  | 12 => v[9]
  | 13 => v[10]
  | 14 => v[11]
  | 15 => v[12]
  | _ => 0

/-- SET preserves slot 7 as an operand; only slots 8 through 15 are spare. -/
theorem setUnrolled_entry (v : Vector K 13) :
    setUnrolled (entrySlot v) = decide (Spare5 v) := by
  simp [setUnrolled, entrySlot, Spare5, Bool.and_assoc]


/-- The shared native branch checks precisely the formal spare coordinates. -/
theorem sharedUnrolled_entry (v : Vector K 13) :
    sharedUnrolled (entrySlot v) = decide (v[4] = 0 ∧ Spare5 v) := by
  have hfactor :
      sharedUnrolled (entrySlot v) =
        (decide (v[4] = 0) && setUnrolled (entrySlot v)) := by
    simp [sharedUnrolled, setUnrolled, entrySlot, Bool.and_assoc]
  rw [hfactor, setUnrolled_entry]
  by_cases h : v[4] = 0 <;> simp [h]

/-- The three original opcodes that share the same target have identical
opcode-specific admission conditions, regardless of operand contents. -/
theorem sharedOpcode_entry (v : Vector K 13)
    (h : opcode? v[0] = some .xor ∨
         opcode? v[0] = some .mulNative ∨
         opcode? v[0] = some .jump) :
    sharedUnrolled (entrySlot v) = entryGuard v := by
  rw [sharedUnrolled_entry]
  rcases h with h | h | h <;> simp [entryGuard, h]

theorem setOpcode_entry (v : Vector K 13)
    (h : opcode? v[0] = some .setConstant) :
    setUnrolled (entrySlot v) = entryGuard v := by
  rw [setUnrolled_entry]
  simp [entryGuard, h]

/-- The inlined shared tail equals the existing formal decoder's verdict
conditional on the already-verified opcode dispatch. -/
theorem sharedOpcode_decoder (v : Vector K 13)
    (h : opcode? v[0] = some .xor ∨
         opcode? v[0] = some .mulNative ∨
         opcode? v[0] = some .jump) :
    sharedUnrolled (entrySlot v) = (decode v).isSome := by
  rw [sharedOpcode_entry v h, entryGuard_eq_decode]

theorem setOpcode_decoder (v : Vector K 13)
    (h : opcode? v[0] = some .setConstant) :
    setUnrolled (entrySlot v) = (decode v).isSome := by
  rw [setOpcode_entry v h, entryGuard_eq_decode]

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.sharedUnrolled_eq_zeroIterator
#print axioms LeanVM.Arithmetization.Research.setUnrolled_eq_zeroIterator
#print axioms LeanVM.Arithmetization.Research.sharedUnrolled_iff
#print axioms LeanVM.Arithmetization.Research.setUnrolled_iff
#print axioms LeanVM.Arithmetization.Research.sharedUnrolled_entry
#print axioms LeanVM.Arithmetization.Research.setUnrolled_entry
#print axioms LeanVM.Arithmetization.Research.sharedOpcode_entry
#print axioms LeanVM.Arithmetization.Research.setOpcode_entry
#print axioms LeanVM.Arithmetization.Research.sharedOpcode_decoder
#print axioms LeanVM.Arithmetization.Research.setOpcode_decoder
