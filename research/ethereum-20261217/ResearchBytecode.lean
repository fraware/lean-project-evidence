import LeanVM.Arithmetization.Bytecode
import Mathlib.Tactic.FinCases
import Mathlib.Tactic.IntervalCases

/-!
Experimental proof candidate against leanEthereum/leanVM
1dc254984ed1ec6e8256bced8fe210871df777e2. No Rust semantics claimed.
-/

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics LeanVM.Arithmetization

/-- Recover the thirteen-coordinate entry from the sixteen-slot row. -/
def entryOfSlots (row : Vector K 16) : Vector K 13 :=
  #v[row[3], row[4], row[5], row[6], row[7], row[8], row[9], row[10], row[11], row[12], row[13], row[14], row[15]]

/-- Decode only if all three leading slots are canonical. -/
def decodeSlots (row : Vector K 16) : Option LeanIsaInstruction :=
  if row[0] = 0 ∧ row[1] = 0 ∧ row[2] = 0 then
    decode (entryOfSlots row)
  else none

/-- The extra three slots are not part of the bus entry. -/
theorem entryOfSlots_instructionSlots (i : LeanIsaInstruction) :
    entryOfSlots (instructionSlots i) = busEntry i := by
  refine Vector.ext fun j hj ↦ ?_
  interval_cases j <;> simp [entryOfSlots, instructionSlots]

/-- Exact characterization of sixteen-slot decoding by the existing encoding. -/
theorem decodeSlots_eq_some_iff {row : Vector K 16} {i : LeanIsaInstruction} :
    decodeSlots row = some i ↔ row = instructionSlots i := by
  constructor
  · intro h
    by_cases hp : row[0] = 0 ∧ row[1] = 0 ∧ row[2] = 0
    · have hd : decode (entryOfSlots row) = some i := by
        simpa [decodeSlots, hp] using h
      have he := decode_eq_some_iff.mp hd
      refine Vector.ext fun j hj ↦ ?_
      interval_cases j
      · simpa [instructionSlots] using hp.1
      · simpa [instructionSlots] using hp.2.1
      · simpa [instructionSlots] using hp.2.2
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[0]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[1]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[2]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[3]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[4]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[5]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[6]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[7]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[8]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[9]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[10]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[11]) he
      · simpa [entryOfSlots, instructionSlots] using
          congrArg (fun v : Vector K 13 => v[12]) he
    · simp [decodeSlots, hp] at h
  · rintro rfl
    have hp : (instructionSlots i)[0] = 0 ∧ (instructionSlots i)[1] = 0 ∧
        (instructionSlots i)[2] = 0 := by simp [instructionSlots]
    simp [decodeSlots, hp, entryOfSlots_instructionSlots, decode_entry]

/-- Rejection is exactly absence from the image of the instruction encoding. -/
theorem decodeSlots_eq_none_iff {row : Vector K 16} :
    decodeSlots row = none ↔ ∀ i, row ≠ instructionSlots i := by
  simp only [Option.eq_none_iff_forall_ne_some, ne_eq, decodeSlots_eq_some_iff]

/-- Slot-major stacking, using an already sized family of instruction rows. -/
def stackRows (logSize : Nat) (rows : Fin (2 ^ logSize) → Vector K 16) : List K :=
  (List.finRange 16).flatMap fun s ↦
    (List.finRange (2 ^ logSize)).map fun pc ↦ (rows pc)[s]

/-- A decodable row family constructs a typed program of the prescribed size. -/
theorem stackRows_of_decodable (logSize : Nat) (hsize : logSize ≤ maxLogBytecode)
    (rows : Fin (2 ^ logSize) → Vector K 16)
    (hr : ∀ pc, ∃ i, decodeSlots (rows pc) = some i) :
    ∃ ins : Fin (2 ^ logSize) → LeanIsaInstruction,
      stackRows logSize rows = LeanVM.bytecodeWords ⟨logSize, hsize, ins⟩ := by
  let ins : Fin (2 ^ logSize) → LeanIsaInstruction :=
    fun pc ↦ Classical.choose (hr pc)
  have he : rows = fun pc ↦ instructionSlots (ins pc) :=
    funext fun pc ↦ decodeSlots_eq_some_iff.mp (Classical.choose_spec (hr pc))
  exact ⟨ins, congrArg (stackRows logSize) he⟩

private theorem bitNat_le_one (b : Bool) : bitNat b ≤ 1 := by
  cases b <;> decide

private theorem oneNat_lt_256 (o : Option (Fin 8)) : oneNat o < 256 := by
  rcases o with _ | s
  · decide
  · fin_cases s <;> decide

/-- A canonical flag word occupies only its thirteen defined bits. -/
theorem canonical_flag_lt (f : KeccakFlags) :
    (keccakFlagWord f).lane.toNat < 8192 := by
  rw [keccakFlagWord_toNat]
  let b := f.toKeccakFlagBits
  have h0 := bitNat_le_one b.odd
  have h1 := bitNat_le_one b.outOdd
  have h2 := bitNat_le_one b.val
  have h3 := bitNat_le_one b.state
  have h4 := bitNat_le_one b.two
  have hp := oneNat_lt_256 b.place
  change flagNat b < 8192
  change 1 * bitNat b.odd + 2 * bitNat b.outOdd + 4 * bitNat b.val +
    8 * bitNat b.state + 16 * bitNat b.two + 32 * oneNat b.place < 8192
  omega

/-- Any word with a high bit set is rejected by the formal flag decoder. -/
theorem flag_decoder_rejects_high_bits (w : K) (h : 8192 ≤ w.lane.toNat) :
    keccakFlags? w = none := by
  cases hd : keccakFlags? w with
  | none => rfl
  | some f =>
    have he := keccakFlags?_eq_some_iff.mp hd
    have hb := canonical_flag_lt f
    rw [he] at h
    omega

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.entryOfSlots_instructionSlots
#print axioms LeanVM.Arithmetization.Research.decodeSlots_eq_some_iff
#print axioms LeanVM.Arithmetization.Research.decodeSlots_eq_none_iff
#print axioms LeanVM.Arithmetization.Research.stackRows_of_decodable
#print axioms LeanVM.Arithmetization.Research.canonical_flag_lt
#print axioms LeanVM.Arithmetization.Research.flag_decoder_rejects_high_bits
