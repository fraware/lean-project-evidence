import ResearchDeref
import ResearchKeccak
import ResearchComposition

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics

/-!
One complete Boolean admission model using the six native handler families
for the exact compiled source program. It composes existing Lean-kernel-checked
handler/decoder proofs and the independent byte-slice/root-loop theorem.

The dispatch is selected by the formal opcode? function: this is a source
semantic model, not an x86-64 operational-semantics proof. The actual linked
entry code, status flags, mode branches and helper calls have independently
pinned structural checks in their respective native workflows.
-/

/-- Source-level native handler family, after a successful opcode selection. -/
def nativeOpcodeEntry (v : Vector K 13) : Bool :=
  match opcode? v[0] with
  | some .xor => sharedUnrolled (entrySlot v)
  | some .mulNative => sharedUnrolled (entrySlot v)
  | some .setConstant => setUnrolled (entrySlot v)
  | some .deref => nativeDerefEntry v
  | some .jump => sharedUnrolled (entrySlot v)
  | some .keccak => inlineKeccakEntry v
  | none => false

/-- All six opcode families obey the existing canonical entry guard. -/
theorem nativeOpcodeEntry_eq_guard (v : Vector K 13) :
    nativeOpcodeEntry v = entryGuard v := by
  cases h : opcode? v[0] with
  | none =>
    simp [nativeOpcodeEntry, entryGuard, h]
  | some op =>
    cases op with
    | xor =>
      simpa [nativeOpcodeEntry, h] using
        sharedOpcode_entry v (Or.inl h)
    | mulNative =>
      simpa [nativeOpcodeEntry, h] using
        sharedOpcode_entry v (Or.inr (Or.inl h))
    | setConstant =>
      simpa [nativeOpcodeEntry, h] using setOpcode_entry v h
    | deref =>
      simpa [nativeOpcodeEntry, h] using nativeDerefEntry_eq_guard v h
    | jump =>
      simpa [nativeOpcodeEntry, h] using
        sharedOpcode_entry v (Or.inr (Or.inr h))
    | keccak =>
      simpa [nativeOpcodeEntry, h] using inlineKeccakEntry_eq_guard v h

theorem nativeOpcodeEntry_eq_decoder (v : Vector K 13) :
    nativeOpcodeEntry v = (decode v).isSome := by
  rw [nativeOpcodeEntry_eq_guard, entryGuard_eq_decode]

/-- Full sixteen-slot row: the first three slots are zero; the selected
native handler family checks the remaining thirteen entry slots. -/
def nativeRow (row : Vector K 16) : Bool :=
  decide (row[0] = 0 ∧ row[1] = 0 ∧ row[2] = 0) &&
    nativeOpcodeEntry (entryOfSlots row)

theorem nativeRow_eq_formal (row : Vector K 16) :
    nativeRow row = rowGuard row := by
  simp only [nativeRow, rowGuard, nativeOpcodeEntry_eq_guard]

theorem nativeRow_eq_decodeSlots (row : Vector K 16) :
    nativeRow row = (decodeSlots row).isSome := by
  rw [nativeRow_eq_formal, rowGuard_eq_decode]

theorem nativeRow_image_iff (row : Vector K 16) :
    nativeRow row = true ↔ ∃ i : LeanIsaInstruction, row = instructionSlots i := by
  rw [nativeRow_eq_formal, rowGuard_eq_true_iff]

/-- Fail-closed row load using the unified source-level native row model. -/
def nativeCheckedRow (read : BitVec 64 → Option K)
    (base n : BitVec 64) (pc : Nat) : Bool :=
  decide (∀ s : Fin 16,
    (read (byteAddress base (slotWord n s.val pc))).isSome = true) &&
  nativeRow (Vector.ofFn fun s : Fin 16 =>
    (read (byteAddress base (slotWord n s.val pc))).getD 0)

theorem nativeCheckedRow_eq_checkedRow (read : BitVec 64 → Option K)
    (base n : BitVec 64) (pc : Nat) :
    nativeCheckedRow read base n pc = checkedRow read base n pc := by
  let row : Vector K 16 := Vector.ofFn fun s : Fin 16 =>
    (read (byteAddress base (slotWord n s.val pc))).getD 0
  let allLoaded : Bool := decide (∀ s : Fin 16,
    (read (byteAddress base (slotWord n s.val pc))).isSome = true)
  change allLoaded && nativeRow row = allLoaded && rowGuard row
  exact congrArg (fun b : Bool => allLoaded && b) (nativeRow_eq_formal row)

/-- The modeled native admission combines the compiled baseline shape
predicate, every native-handler family and the short-circuit root scan. -/
noncomputable def allHandlersAdmission (read : BitVec 64 → Option K)
    (base len : BitVec 64) : Option Bool := by
  classical
  exact if baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len then
    rootTail
      (fun pc => nativeCheckedRow read base (len >>> (4 : Nat)) pc)
      (len >>> (4 : Nat)).toNat 0
      (len >>> (4 : Nat)).toNat
  else some false

theorem allHandlersAdmission_eq_abstract (read : BitVec 64 → Option K)
    (base len : BitVec 64) :
    allHandlersAdmission read base len = abstractNativeAdmission read base len := by
  classical
  have he : (fun pc => nativeCheckedRow read base (len >>> (4 : Nat)) pc) =
      (fun pc => checkedRow read base (len >>> (4 : Nat)) pc) := by
    funext pc
    exact nativeCheckedRow_eq_checkedRow read base (len >>> (4 : Nat)) pc
  simp [allHandlersAdmission, abstractNativeAdmission, he]

/-- Full conditional source-model image theorem, including all six opcode
handler cases and every byte of the input slice. This is the intended target
specification for the still-open native machine simulation. -/
theorem allHandlersAdmission_iff
    {read : BitVec 64 → Option (BitVec 8)}
    {base len : BitVec 64} {words : List K}
    (hlen : len.toNat = words.length)
    (hm : ByteSlice read base words) :
    allHandlersAdmission (readLittleEndian read) base len = some true ↔
      ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
  rw [allHandlersAdmission_eq_abstract]
  exact abstractNativeAdmission_iff hlen hm

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.nativeOpcodeEntry_eq_guard
#print axioms LeanVM.Arithmetization.Research.nativeOpcodeEntry_eq_decoder
#print axioms LeanVM.Arithmetization.Research.nativeRow_eq_formal
#print axioms LeanVM.Arithmetization.Research.nativeRow_eq_decodeSlots
#print axioms LeanVM.Arithmetization.Research.nativeRow_image_iff
#print axioms LeanVM.Arithmetization.Research.nativeCheckedRow_eq_checkedRow
#print axioms LeanVM.Arithmetization.Research.allHandlersAdmission_eq_abstract
#print axioms LeanVM.Arithmetization.Research.allHandlersAdmission_iff
