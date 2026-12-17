import ResearchBytecode

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics

/-! Machine-word arithmetic and sequential loop refinement for the Rust guard.
The memory view is abstract (word reads), not the x86-64 operational semantics.
The power-of-two predicate is deliberately mathematical until the actual
compiled instruction sequence has been inspected. -/

def wordShape (len : BitVec 64) : Prop :=
  let n := len >>> (4 : Nat)
  Nat.isPowerOfTwo n.toNat ∧ len = n <<< (4 : Nat) ∧ n.toNat ≤ 2 ^ maxLogBytecode

theorem wordCount (len : BitVec 64) :
    (len >>> (4 : Nat)).toNat = len.toNat / 16 := by
  rw [BitVec.toNat_ushiftRight, Nat.shiftRight_eq_div_pow]
  rfl

theorem wordShape_iff (len : BitVec 64) :
    wordShape len ↔ shapeModel len.toNat := by
  have hn := wordCount len
  have hbound := len.isLt
  have hmul : (len >>> (4 : Nat)).toNat * 16 < 2 ^ 64 := by omega
  have hs : ((len >>> (4 : Nat)) <<< (4 : Nat)).toNat = 16 * (len.toNat / 16) := by
    rw [BitVec.toNat_shiftLeft, Nat.shiftLeft_eq]
    change ((len >>> (4 : Nat)).toNat * 16) % (2 ^ 64) = _
    rw [Nat.mod_eq_of_lt hmul, hn, Nat.mul_comm]
  unfold wordShape shapeModel
  constructor
  · rintro ⟨hp, he, hc⟩
    exact ⟨hn ▸ hp, (congrArg BitVec.toNat he).trans hs, hn ▸ hc⟩
  · rintro ⟨hp, he, hc⟩
    exact ⟨hn.symm ▸ hp, BitVec.eq_of_toNat_eq (he.trans hs.symm), hn.symm ▸ hc⟩

/-- A valid shape bounds all native index and byte-offset arithmetic, including
the maximum supported 2^30 instructions. -/
theorem shape_bounds {len : BitVec 64} (h : wordShape len) :
    0 < (len >>> (4 : Nat)).toNat ∧ len.toNat ≤ 2 ^ 34 ∧
    8 * len.toNat ≤ 2 ^ 37 := by
  obtain ⟨k, hk, he⟩ := (shapeModel_iff _).mp ((wordShape_iff _).mp h)
  have hk' : k ≤ 30 := hk
  have hpow : 2 ^ k ≤ (2 : Nat)^30 := Nat.pow_le_pow_right (by decide) hk'
  have hpos : 0 < (2 : Nat)^k := by positivity
  rw [wordCount]
  omega

def slotWord (n : BitVec 64) (s pc : Nat) : BitVec 64 :=
  BitVec.ofNat 64 s * n + BitVec.ofNat 64 pc

theorem slotWord_exact {n : BitVec 64} (hn : n.toNat ≤ 2 ^ 30)
    (s : Fin 16) (pc : Fin n.toNat) :
    (slotWord n s.val pc.val).toNat = s.val * n.toNat + pc.val ∧
    (slotWord n s.val pc.val).toNat < 16 * n.toNat := by
  have hi : s.val * n.toNat + pc.val < 16 * n.toNat := by
    calc
      s.val * n.toNat + pc.val < s.val * n.toNat + n.toNat := Nat.add_lt_add_left pc.isLt _
      _ = (s.val + 1) * n.toNat := by rw [Nat.add_mul, Nat.one_mul]
      _ ≤ 16 * n.toNat := Nat.mul_le_mul_right _ (by omega)
  have hmul : s.val * n.toNat < 2^64 := by omega
  have hpc : pc.val < 2^64 := by omega
  have hs : s.val < 2^64 := by omega
  unfold slotWord
  have h1 : (BitVec.ofNat 64 s.val * n).toNat = s.val * n.toNat := by
    rw [BitVec.toNat_mul, BitVec.toNat_ofNat, Nat.mod_eq_of_lt hs, Nat.mod_eq_of_lt hmul]
  have h2 : (BitVec.ofNat 64 s.val * n + BitVec.ofNat 64 pc.val).toNat =
      s.val * n.toNat + pc.val := by
    rw [BitVec.toNat_add, h1, BitVec.toNat_ofNat, Nat.mod_eq_of_lt hpc,
      Nat.mod_eq_of_lt (by omega : s.val * n.toNat + pc.val < 2^64)]
  exact ⟨h2, h2 ▸ hi⟩

def byteAddress (base index : BitVec 64) : BitVec 64 := base + (index <<< (3 : Nat))

theorem byteAddress_exact {base index : BitVec 64} {len : Nat}
    (hmap : base.toNat + 8 * len ≤ 2^64) (hi : index.toNat < len) :
    (byteAddress base index).toNat = base.toNat + 8 * index.toNat ∧
    (byteAddress base index).toNat + 8 ≤ base.toNat + 8 * len := by
  have hm : index.toNat * 8 < 2^64 := by omega
  have hs : (index <<< (3 : Nat)).toNat = 8 * index.toNat := by
    rw [BitVec.toNat_shiftLeft, Nat.shiftLeft_eq]
    change (index.toNat * 8) % (2^64) = _
    rw [Nat.mod_eq_of_lt hm, Nat.mul_comm]
  unfold byteAddress
  rw [BitVec.toNat_add, hs, Nat.mod_eq_of_lt (by omega : base.toNat + 8 * index.toNat < 2^64)]
  exact ⟨rfl, by omega⟩

/-- Abstract read-only memory relation, with mapped aligned eight-byte words.
No default value is allowed on a missing read. -/
def WordSlice (read : BitVec 64 → Option K) (base : BitVec 64) (words : List K) : Prop :=
  base.toNat % 8 = 0 ∧ base.toNat + 8 * words.length ≤ 2^64 ∧
  ∀ i : Fin words.length, read (byteAddress base (BitVec.ofNat 64 i.val)) = some words[i]

/-- Every load made by the slot-indexing expression of the source guard is
in bounds, nonwrapping and returns the prescribed word. -/
theorem slot_read {read : BitVec 64 → Option K} {base len : BitVec 64} {words : List K}
    (hs : wordShape len) (hlen : len.toNat = words.length) (hm : WordSlice read base words)
    (s : Fin 16) (pc : Fin (len >>> (4 : Nat)).toNat) :
    read (byteAddress base (slotWord (len >>> (4 : Nat)) s.val pc.val)) =
      some (rawRows (len >>> (4 : Nat)).toNat words pc)[s] := by
  have hcap : (len >>> (4 : Nat)).toNat ≤ 2^30 := hs.2.2
  obtain ⟨he, hi⟩ := slotWord_exact hcap s pc
  have hlen' : words.length = 16 * (len >>> (4 : Nat)).toNat := by
    rw [wordCount, ← hlen]
    exact ((wordShape_iff _).mp hs).2.1
  have hib : s.val * (len >>> (4 : Nat)).toNat + pc.val < words.length := by omega
  let i : Fin words.length := ⟨_, hib⟩
  have hx : BitVec.ofNat 64 i.val = slotWord (len >>> (4 : Nat)) s.val pc.val := by
    apply BitVec.eq_of_toNat_eq
    rw [BitVec.toNat_ofNat, Nat.mod_eq_of_lt (by omega : i.val < 2^64)]
    exact he.symm
  rw [← hx, hm.2.2 i]
  simp only [rawRows, Vector.getElem_ofFn, List.getElem?_eq_getElem hib, Option.getD_some]
  rfl

/-- A short-circuit forward scan. The invariant is independent of the order
in which the compiler chooses to check the individual row fields. -/
def scanRows (check : Nat → Bool) (start : Nat) : Nat → Bool
  | 0 => true
  | count + 1 => check start && scanRows check (start + 1) count

theorem scanRows_iff (check : Nat → Bool) (start count : Nat) :
    scanRows check start count = true ↔ ∀ i : Nat, i < count → check (start + i) = true := by
  induction count generalizing start with
  | zero => simp [scanRows]
  | succ count ih =>
    rw [scanRows, Bool.and_eq_true, ih]
    constructor
    · rintro ⟨h0, hr⟩ i hi
      cases i with
      | zero => simpa using h0
      | succ i =>
        have h := hr i (by omega)
        simpa [Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using h
    · intro h
      exact ⟨by simpa using h 0 (by omega), fun i hi => by
        simpa [Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using h (i+1) (by omega)⟩

def memoryRow (read : BitVec 64 → Option K) (base n : BitVec 64) (pc : Nat) :
    Option (Vector K 16) :=
  (List.finRange 16).mapM (fun s => read (byteAddress base (slotWord n s.val pc))) |>.bind
    (fun xs => if h : xs.length = 16 then some ⟨xs.toArray, by simpa using h⟩ else none)

/-- Abstract machine-word admission model. It does not claim that any
particular native instruction sequence implements this model. -/
def wordAdmission (read : BitVec 64 → Option K) (base len : BitVec 64) : Prop :=
  wordShape len ∧ ∀ pc : Fin (len >>> (4 : Nat)).toNat,
    ∃ row, memoryRow read base (len >>> (4 : Nat)) pc.val = some row ∧ rowGuard row = true

private theorem memoryRow_eq {read : BitVec 64 → Option K} {base len : BitVec 64} {words : List K}
    (hs : wordShape len) (hlen : len.toNat = words.length) (hm : WordSlice read base words)
    (pc : Fin (len >>> (4 : Nat)).toNat) :
    memoryRow read base (len >>> (4 : Nat)) pc.val =
      some (rawRows (len >>> (4 : Nat)).toNat words pc) := by
  have hh : ∀ s : Fin 16, read (byteAddress base (slotWord (len >>> (4 : Nat)) s.val pc.val)) =
      some (rawRows (len >>> (4 : Nat)).toNat words pc)[s] := fun s => slot_read hs hlen hm s pc
  unfold memoryRow
  simp only [hh, List.mapM_some]
  have he : (List.finRange 16).map (fun s => (rawRows (len >>> (4 : Nat)).toNat words pc)[s]) =
      (rawRows (len >>> (4 : Nat)).toNat words pc).toList := by
    apply List.ext_getElem
    · simp
    · intro i hi hj
      simp
  rw [he]
  simp

theorem wordAdmission_iff {read : BitVec 64 → Option K} {base len : BitVec 64} {words : List K}
    (hlen : len.toNat = words.length) (hm : WordSlice read base words) :
    wordAdmission read base len ↔ ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words := by
  rw [← rawProgramGuard_iff]
  constructor
  · rintro ⟨hs, hr⟩
    refine ⟨hlen ▸ (wordShape_iff _).mp hs, ?_⟩
    have hn : (len >>> (4 : Nat)).toNat = words.length / 16 := (wordCount len).trans (congrArg (· / 16) hlen)
    intro pc
    let j : Fin (len >>> (4 : Nat)).toNat := ⟨pc.val, by rw [hn]; exact pc.isLt⟩
    obtain ⟨row, he, hv⟩ := hr j
    rw [memoryRow_eq hs hlen hm j] at he
    cases he
    simpa [rawRows, j, hn] using hv
  · rintro ⟨hs, hr⟩
    have hshape : wordShape len := (wordShape_iff _).mpr (hlen.symm ▸ hs)
    refine ⟨hshape, ?_⟩
    have hn : (len >>> (4 : Nat)).toNat = words.length / 16 := (wordCount len).trans (congrArg (· / 16) hlen)
    intro pc
    refine ⟨_, memoryRow_eq hshape hlen hm pc, ?_⟩
    let j : Fin (words.length / 16) := ⟨pc.val, by rw [← hn]; exact pc.isLt⟩
    simpa [rawRows, j, hn] using hr j

end LeanVM.Arithmetization.Research
#print axioms LeanVM.Arithmetization.Research.wordCount
#print axioms LeanVM.Arithmetization.Research.wordShape_iff
#print axioms LeanVM.Arithmetization.Research.shape_bounds
#print axioms LeanVM.Arithmetization.Research.slotWord_exact
#print axioms LeanVM.Arithmetization.Research.byteAddress_exact
#print axioms LeanVM.Arithmetization.Research.slot_read
#print axioms LeanVM.Arithmetization.Research.scanRows_iff
#print axioms LeanVM.Arithmetization.Research.wordAdmission_iff
