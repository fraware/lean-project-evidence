import LeanVM.Arithmetization.Bytecode
import Mathlib.Tactic.FinCases
import Mathlib.Tactic.IntervalCases
import Mathlib.Data.List.OfFn
import Mathlib.Tactic.Positivity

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

/-- Arithmetic transcription of the Rust flag guard: reject high bits, count
the ten possible write-mode bits, and impose the two layout restrictions.
The connection to native shifts and count_ones remains a separate obligation. -/
def flagModel (n : Nat) : Bool :=
  decide (n < 8192) &&
    (((List.range 10).filter fun k ↦ wordBit n (k + 3)).length == 1) &&
    !(wordBit n 1 && !wordBit n 3) &&
    !(wordBit n 2 && wordBit n 0)

-- The bounded part is partitioned into 32 closed kernel decisions of 256 cases.
private theorem flagModel_small (lo : Fin 32) :
    ∀ hi : Fin 256,
      flagModel (lo.val + 32 * hi.val) =
        (keccakFlags? (K.ofBits (lo.val + 32 * hi.val))).isSome := by
  fin_cases lo <;> decide +kernel

/-- All 64-bit flag words, not only the bounded test corpus. -/
theorem flagModel_eq_decoder (w : K) :
    flagModel w.lane.toNat = (keccakFlags? w).isSome := by
  by_cases h : w.lane.toNat < 8192
  · let lo : Fin 32 := ⟨w.lane.toNat % 32, Nat.mod_lt _ (by decide)⟩
    let hi : Fin 256 := ⟨w.lane.toNat / 32, by omega⟩
    have hn : lo.val + 32 * hi.val = w.lane.toNat := by
      dsimp [lo, hi]
      omega
    have hw : K.ofBits w.lane.toNat = w := by
      cases w
      simp [K.ofBits]
    simpa only [hn, hw] using flagModel_small lo hi
  · have hd := flag_decoder_rejects_high_bits w (by omega)
    simp [flagModel, h, hd]

/-- The three allowed DEREF flag pairs in the native guard. -/
def derefGuard (a b : K) : Bool :=
  decide ((a = 0 ∧ b = 0) ∨ (a = 1 ∧ b = 0) ∨ (a = 0 ∧ b = 1))

theorem derefGuard_eq_decoder (a b : K) :
    derefGuard a b = (derefMode? a b).isSome := by
  by_cases h0 : a = 0 ∧ b = 0 <;>
    by_cases h1 : a = 1 ∧ b = 0 <;>
    by_cases h2 : a = 0 ∧ b = 1 <;>
    simp [derefGuard, derefMode?, h0, h1, h2]

/-- The seven trailing zeros after the DEREF mode pair. -/
def DerefSpare (v : Vector K 13) : Prop :=
  v[6] = 0 ∧ v[7] = 0 ∧ v[8] = 0 ∧ v[9] = 0 ∧
  v[10] = 0 ∧ v[11] = 0 ∧ v[12] = 0

instance (v : Vector K 13) : Decidable (DerefSpare v) := by
  unfold DerefSpare
  infer_instance

/-- The opcode-specific guard on the thirteen entry coordinates.
Operand lanes themselves remain unrestricted. -/
def entryGuard (v : Vector K 13) : Bool :=
  match opcode? v[0] with
  | some .xor => decide (v[4] = 0 ∧ Spare5 v)
  | some .mulNative => decide (v[4] = 0 ∧ Spare5 v)
  | some .setConstant => decide (Spare5 v)
  | some .deref => derefGuard v[4] v[5] && decide (DerefSpare v)
  | some .jump => decide (v[4] = 0 ∧ Spare5 v)
  | some .keccak => flagModel v[11].lane.toNat && decide (v[12] = 0)
  | none => false

/-- The opcode-specific guard accepts exactly when formal decoding succeeds. -/
theorem entryGuard_eq_decode (v : Vector K 13) :
    entryGuard v = (decode v).isSome := by
  cases h : opcode? v[0] with
  | none => simp [entryGuard, decode, h]
  | some op =>
    cases op with
    | xor =>
      by_cases hz : v[4] = 0 ∧ Spare5 v <;> simp [entryGuard, decode, h, hz]
    | mulNative =>
      by_cases hz : v[4] = 0 ∧ Spare5 v <;> simp [entryGuard, decode, h, hz]
    | setConstant =>
      by_cases hz : Spare5 v <;> simp [entryGuard, decode, h, hz]
    | jump =>
      by_cases hz : v[4] = 0 ∧ Spare5 v <;> simp [entryGuard, decode, h, hz]
    | deref =>
      cases hd : derefMode? v[4] v[5] <;>
        by_cases hz : v[6] = 0 ∧ v[7] = 0 ∧ v[8] = 0 ∧ v[9] = 0 ∧
          v[10] = 0 ∧ v[11] = 0 ∧ v[12] = 0 <;>
        simp [entryGuard, decode, h, derefGuard_eq_decoder, hd, DerefSpare, hz]
    | keccak =>
      cases hf : keccakFlags? v[11] <;>
        by_cases hz : v[12] = 0 <;>
        simp [entryGuard, decode, h, flagModel_eq_decoder, hf, hz]

/-- Rust-style row admission, expressed using the formal opcode decoder. -/
def rowGuard (row : Vector K 16) : Bool :=
  decide (row[0] = 0 ∧ row[1] = 0 ∧ row[2] = 0) && entryGuard (entryOfSlots row)

theorem rowGuard_eq_decode (row : Vector K 16) :
    rowGuard row = (decodeSlots row).isSome := by
  by_cases hp : row[0] = 0 ∧ row[1] = 0 ∧ row[2] = 0 <;>
    simp [rowGuard, decodeSlots, hp, entryGuard_eq_decode]

/-- The modeled guard recognizes precisely the canonical sixteen-slot encoding image. -/
theorem rowGuard_eq_true_iff (row : Vector K 16) :
    rowGuard row = true ↔ ∃ i, row = instructionSlots i := by
  rw [rowGuard_eq_decode]
  constructor
  · intro h
    cases hd : decodeSlots row with
    | none => simp [hd] at h
    | some i => exact ⟨i, decodeSlots_eq_some_iff.mp hd⟩
  · rintro ⟨i, hi⟩
    simp [decodeSlots_eq_some_iff.mpr hi]

/-- The six formal opcode words equal their native numeric constants. -/
theorem opcode_word_codes :
    [Opcode.xor.busCode, Opcode.mulNative.busCode, Opcode.setConstant.busCode,
      Opcode.deref.busCode, Opcode.jump.busCode, Opcode.keccak.busCode] =
    [K.ofBits 1, K.ofBits 2, K.ofBits 4, K.ofBits 8, K.ofBits 16, K.ofBits 32] := by
  decide +kernel

/-- The arithmetic length guard on a mathematical slice length. Machine-word
shift and slice validity are intentionally outside this transcription. -/
def shapeModel (len : Nat) : Prop :=
  Nat.isPowerOfTwo (len / 16) ∧ len = 16 * (len / 16) ∧
    len / 16 ≤ 2 ^ maxLogBytecode

theorem shapeModel_iff (len : Nat) :
    shapeModel len ↔ ∃ k : Nat, k ≤ maxLogBytecode ∧ len = 16 * 2 ^ k := by
  constructor
  · rintro ⟨⟨k, hk⟩, hlen, hcap⟩
    refine ⟨k, ?_, ?_⟩
    · rw [hk] at hcap
      exact (Nat.pow_le_pow_iff_right (by decide : 1 < 2)).mp hcap
    · rw [hlen, hk]
  · rintro ⟨k, hk, hlen⟩
    have hn : len / 16 = 2 ^ k := by omega
    exact ⟨⟨k, hn⟩, by rw [hn, ← hlen],
      by rw [hn]; exact (Nat.pow_le_pow_iff_right (by decide : 1 < 2)).mpr hk⟩

private theorem slotIndex_lt {n : Nat} (s : Fin 16) (pc : Fin n) :
    s.val * n + pc.val < 16 * n := by
  calc
    s.val * n + pc.val < s.val * n + n := Nat.add_lt_add_left pc.isLt _
    _ = (s.val + 1) * n := by rw [Nat.add_mul, Nat.one_mul]
    _ ≤ 16 * n := Nat.mul_le_mul_right _ (by omega)

private theorem slotIndex_div_mod {n : Nat} (hn : 0 < n) (s : Fin 16) (pc : Fin n) :
    (s.val * n + pc.val) / n = s.val ∧
      (s.val * n + pc.val) % n = pc.val :=
  (Nat.div_mod_unique hn).2 ⟨by ac_rfl, pc.isLt⟩

/-- Slot-major stacking is precisely enumeration by the quotient and remainder
of the linear index. This is the indexing rule of the Rust slice guard. -/
theorem stackRows_eq_ofFn (k : Nat) (rows : Fin (2 ^ k) → Vector K 16) :
    stackRows k rows =
      List.ofFn (fun j : Fin (16 * 2 ^ k) ↦
        (rows ⟨j.val % 2 ^ k, Nat.mod_lt _ (by positivity)⟩)[j.val / 2 ^ k]'(
          (Nat.div_lt_iff_lt_mul (by positivity)).2 j.isLt)) := by
  rw [List.ofFn_mul]
  simp only [stackRows, List.flatMap_def, List.finRange, List.map_ofFn, Function.comp_def]
  apply congrArg List.flatten
  apply congrArg List.ofFn
  funext s
  apply congrArg List.ofFn
  funext pc
  have hh := slotIndex_div_mod (by positivity : 0 < 2 ^ k) s pc
  simp only [hh.1, hh.2]
  rfl

theorem stackRows_length (k : Nat) (rows : Fin (2 ^ k) → Vector K 16) :
    (stackRows k rows).length = 16 * 2 ^ k := by
  rw [stackRows_eq_ofFn, List.length_ofFn]

/-- Row reconstruction from an arbitrary input sequence. The fallback is
unreachable under the length guard, as the following inverse proves. -/
def rawRows (n : Nat) (words : List K) (pc : Fin n) : Vector K 16 :=
  Vector.ofFn fun s ↦ words[s.val * n + pc.val]?.getD 0

/-- Extraction and restacking reconstruct every input of the correct length. -/
theorem stackRows_rawRows (k : Nat) (words : List K)
    (hlen : words.length = 16 * 2 ^ k) :
    stackRows k (rawRows (2 ^ k) words) = words := by
  rw [stackRows_eq_ofFn]
  apply List.ext_getElem
  · simp [hlen]
  · intro j hj₁ hj₂
    have hindex : j / 2 ^ k * 2 ^ k + j % 2 ^ k = j := by
      simpa [Nat.mul_comm, Nat.add_comm] using Nat.mod_add_div j (2 ^ k)
    simp only [List.getElem_ofFn, rawRows, Vector.getElem_ofFn,
      hindex, List.getElem?_eq_getElem hj₂, Option.getD_some]

/-- Conversely, reading a stack gives exactly the rows that were encoded. -/
theorem rawRows_stackRows (k : Nat) (rows : Fin (2 ^ k) → Vector K 16) :
    rawRows (2 ^ k) (stackRows k rows) = rows := by
  funext pc
  refine Vector.ext fun j hj ↦ ?_
  have hi := slotIndex_lt ⟨j, hj⟩ pc
  have hh := slotIndex_div_mod (by positivity : 0 < 2 ^ k) ⟨j, hj⟩ pc
  simp only [rawRows, Vector.getElem_ofFn, stackRows_eq_ofFn,
    List.getElem?_ofFn, hi, dite_eq_left, Option.getD_some, hh.1, hh.2]

/-- Arithmetic source-level model of the raw slice admission guard. The
Nat operations and K representation are not a formal Rust operational semantics. -/
def rawProgramGuard (words : List K) : Prop :=
  shapeModel words.length ∧
    ∀ pc : Fin (words.length / 16), rowGuard (rawRows (words.length / 16) words pc) = true

/-- Exact image theorem for the modeled guard over arbitrary finite raw input. -/
theorem rawProgramGuard_iff (words : List K) :
    rawProgramGuard words ↔ ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
  constructor
  · rintro ⟨hs, hr⟩
    obtain ⟨k, hk, hlen⟩ := (shapeModel_iff _).mp hs
    have hn : words.length / 16 = 2 ^ k := by omega
    rw [hn] at hr
    have hd : ∀ pc, ∃ i, decodeSlots (rawRows (2 ^ k) words pc) = some i := by
      intro pc
      obtain ⟨i, hi⟩ := (rowGuard_eq_true_iff _).mp (hr pc)
      exact ⟨i, decodeSlots_eq_some_iff.mpr hi⟩
    obtain ⟨ins, he⟩ := stackRows_of_decodable k hk (rawRows (2 ^ k) words) hd
    exact ⟨⟨k, hk, ins⟩, he.symm.trans (stackRows_rawRows k words hlen)⟩
  · rintro ⟨p, rfl⟩
    change rawProgramGuard (stackRows p.logSize (fun pc ↦ instructionSlots (p.instructions pc)))
    have hlen := stackRows_length p.logSize (fun pc ↦ instructionSlots (p.instructions pc))
    have hn : (stackRows p.logSize (fun pc ↦ instructionSlots (p.instructions pc))).length / 16 =
        2 ^ p.logSize := by omega
    refine ⟨(shapeModel_iff _).mpr ⟨p.logSize, p.logSize_le, hlen⟩, ?_⟩
    rw [hn, rawRows_stackRows]
    intro pc
    exact (rowGuard_eq_true_iff _).mpr ⟨p.instructions pc, rfl⟩

/-- The finite 64-bit flag image used as the machine/specification interface. -/
def acceptedWordImage (x : BitVec 64) : Bool :=
  (x == 8#64) ||
  (x == 9#64) ||
  (x == 10#64) ||
  (x == 11#64) ||
  (x == 12#64) ||
  (x == 14#64) ||
  (x == 16#64) ||
  (x == 17#64) ||
  (x == 20#64) ||
  (x == 32#64) ||
  (x == 33#64) ||
  (x == 36#64) ||
  (x == 64#64) ||
  (x == 65#64) ||
  (x == 68#64) ||
  (x == 128#64) ||
  (x == 129#64) ||
  (x == 132#64) ||
  (x == 256#64) ||
  (x == 257#64) ||
  (x == 260#64) ||
  (x == 512#64) ||
  (x == 513#64) ||
  (x == 516#64) ||
  (x == 1024#64) ||
  (x == 1025#64) ||
  (x == 1028#64) ||
  (x == 2048#64) ||
  (x == 2049#64) ||
  (x == 2052#64) ||
  (x == 4096#64) ||
  (x == 4097#64) ||
  (x == 4100#64)

private theorem flagImage_small (lo : Fin 32) :
    ∀ hi : Fin 256,
      acceptedWordImage (BitVec.ofNat 64 (lo.val + 32 * hi.val)) =
        (keccakFlags? (K.ofBits (lo.val + 32 * hi.val))).isSome := by
  fin_cases lo <;> decide +kernel

private theorem flagImage_high (x : BitVec 64) (h : 8192#64 ≤ x) :
    acceptedWordImage x = false := by
  have hh : 8192 ≤ x.toNat := h
  have hne (n : Nat) (hn : n < 8192) : x ≠ BitVec.ofNat 64 n := by
    intro he
    have he' := congrArg BitVec.toNat he
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega : n < 2 ^ 64)] at he'
    omega
  simp [acceptedWordImage, show x ≠ 8#64 from hne 8 (by decide),
    show x ≠ 9#64 from hne 9 (by decide),
    show x ≠ 10#64 from hne 10 (by decide),
    show x ≠ 11#64 from hne 11 (by decide),
    show x ≠ 12#64 from hne 12 (by decide),
    show x ≠ 14#64 from hne 14 (by decide),
    show x ≠ 16#64 from hne 16 (by decide),
    show x ≠ 17#64 from hne 17 (by decide),
    show x ≠ 20#64 from hne 20 (by decide),
    show x ≠ 32#64 from hne 32 (by decide),
    show x ≠ 33#64 from hne 33 (by decide),
    show x ≠ 36#64 from hne 36 (by decide),
    show x ≠ 64#64 from hne 64 (by decide),
    show x ≠ 65#64 from hne 65 (by decide),
    show x ≠ 68#64 from hne 68 (by decide),
    show x ≠ 128#64 from hne 128 (by decide),
    show x ≠ 129#64 from hne 129 (by decide),
    show x ≠ 132#64 from hne 132 (by decide),
    show x ≠ 256#64 from hne 256 (by decide),
    show x ≠ 257#64 from hne 257 (by decide),
    show x ≠ 260#64 from hne 260 (by decide),
    show x ≠ 512#64 from hne 512 (by decide),
    show x ≠ 513#64 from hne 513 (by decide),
    show x ≠ 516#64 from hne 516 (by decide),
    show x ≠ 1024#64 from hne 1024 (by decide),
    show x ≠ 1025#64 from hne 1025 (by decide),
    show x ≠ 1028#64 from hne 1028 (by decide),
    show x ≠ 2048#64 from hne 2048 (by decide),
    show x ≠ 2049#64 from hne 2049 (by decide),
    show x ≠ 2052#64 from hne 2052 (by decide),
    show x ≠ 4096#64 from hne 4096 (by decide),
    show x ≠ 4097#64 from hne 4097 (by decide),
    show x ≠ 4100#64 from hne 4100 (by decide)]

/-- A common exact finite interface over every 64-bit word. -/
theorem flagImage_eq_decoder (w : K) :
    acceptedWordImage w.lane.toBitVec = (keccakFlags? w).isSome := by
  by_cases h : w.lane.toNat < 8192
  · let lo : Fin 32 := ⟨w.lane.toNat % 32, Nat.mod_lt _ (by decide)⟩
    let hi : Fin 256 := ⟨w.lane.toNat / 32, by omega⟩
    have hn : lo.val + 32 * hi.val = w.lane.toNat := by
      dsimp [lo, hi]
      omega
    have hw : K.ofBits w.lane.toNat = w := by
      cases w
      simp [K.ofBits]
    have hx : BitVec.ofNat 64 w.lane.toNat = w.lane.toBitVec := by
      apply BitVec.eq_of_toNat_eq
      simp [Nat.mod_eq_of_lt w.lane.toNat_lt]
    simpa only [hn, hw, hx] using flagImage_small lo hi
  · have hd := flag_decoder_rejects_high_bits w (by omega)
    have hx : 8192#64 ≤ w.lane.toBitVec := by
      change 8192 ≤ w.lane.toNat
      omega
    rw [flagImage_high _ hx, hd]
    rfl

end LeanVM.Arithmetization.Research

#print axioms LeanVM.Arithmetization.Research.entryOfSlots_instructionSlots
#print axioms LeanVM.Arithmetization.Research.decodeSlots_eq_some_iff
#print axioms LeanVM.Arithmetization.Research.decodeSlots_eq_none_iff
#print axioms LeanVM.Arithmetization.Research.stackRows_of_decodable
#print axioms LeanVM.Arithmetization.Research.canonical_flag_lt
#print axioms LeanVM.Arithmetization.Research.flag_decoder_rejects_high_bits
#print axioms LeanVM.Arithmetization.Research.flagModel_eq_decoder
#print axioms LeanVM.Arithmetization.Research.derefGuard_eq_decoder
#print axioms LeanVM.Arithmetization.Research.entryGuard_eq_decode
#print axioms LeanVM.Arithmetization.Research.rowGuard_eq_decode
#print axioms LeanVM.Arithmetization.Research.rowGuard_eq_true_iff
#print axioms LeanVM.Arithmetization.Research.opcode_word_codes
#print axioms LeanVM.Arithmetization.Research.shapeModel_iff
#print axioms LeanVM.Arithmetization.Research.stackRows_eq_ofFn
#print axioms LeanVM.Arithmetization.Research.stackRows_length
#print axioms LeanVM.Arithmetization.Research.stackRows_rawRows
#print axioms LeanVM.Arithmetization.Research.rawRows_stackRows
#print axioms LeanVM.Arithmetization.Research.rawProgramGuard_iff
#print axioms LeanVM.Arithmetization.Research.flagImage_eq_decoder
