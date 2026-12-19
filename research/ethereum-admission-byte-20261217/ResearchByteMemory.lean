import ResearchAdmission

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters LeanVM.Semantics

/-! A byte-addressed, partial-memory refinement and the shared outer-loop
control-flow model. This model is not a proof of Kraken/native execution.
Byte loads must succeed; the caller must establish the slice representation. -/

def byteOf (w : K) (j : Nat) : BitVec 8 :=
  BitVec.ofNat 8 (w.lane.toNat / 256^j)

def readLittleEndian (read : BitVec 64 → Option (BitVec 8))
    (p : BitVec 64) : Option K := do
  let a ← read p
  let b ← read (p + 1)
  let c ← read (p + 2)
  let d ← read (p + 3)
  let e ← read (p + 4)
  let f ← read (p + 5)
  let g ← read (p + 6)
  let h ← read (p + 7)
  pure (K.ofBits (a.toNat + 256*b.toNat + 65536*c.toNat +
    16777216*d.toNat + 4294967296*e.toNat + 1099511627776*f.toNat +
    281474976710656*g.toNat + 72057594037927936*h.toNat))

theorem byteOf_toNat (w : K) (j : Nat) :
    (byteOf w j).toNat = w.lane.toNat / 256^j % 256 := by
  rfl

theorem littleEndian_reconstruct (w : K) :
    K.ofBits ((byteOf w 0).toNat + 256*(byteOf w 1).toNat +
      65536*(byteOf w 2).toNat + 16777216*(byteOf w 3).toNat +
      4294967296*(byteOf w 4).toNat + 1099511627776*(byteOf w 5).toNat +
      281474976710656*(byteOf w 6).toNat + 72057594037927936*(byteOf w 7).toNat) = w := by
  simp only [byteOf_toNat]
  have hw := UInt64.toNat_lt w.lane
  have he : w.lane.toNat / 256^0 % 256 + 256*(w.lane.toNat / 256^1 % 256) +
      65536*(w.lane.toNat / 256^2 % 256) + 16777216*(w.lane.toNat / 256^3 % 256) +
      4294967296*(w.lane.toNat / 256^4 % 256) + 1099511627776*(w.lane.toNat / 256^5 % 256) +
      281474976710656*(w.lane.toNat / 256^6 % 256) + 72057594037927936*(w.lane.toNat / 256^7 % 256) = w.lane.toNat := by omega
  rw [he]
  cases w
  simp [K.ofBits]

/-- Every byte of every word is present in memory at the expected address. -/
def ByteSlice (read : BitVec 64 → Option (BitVec 8)) (base : BitVec 64)
    (words : List K) : Prop :=
  base.toNat % 8 = 0 ∧ base.toNat + 8 * words.length ≤ 2^64 ∧
  ∀ (i : Fin words.length) (j : Fin 8),
    read (byteAddress base (BitVec.ofNat 64 i.val) + BitVec.ofNat 64 j.val) =
      some (byteOf words[i] j.val)

theorem byteSlice_wordSlice {read : BitVec 64 → Option (BitVec 8)}
    {base : BitVec 64} {words : List K} (h : ByteSlice read base words) :
    WordSlice (readLittleEndian read) base words := by
  refine ⟨h.1,h.2.1,?_⟩
  intro i
  have h0 := h.2.2 i (0 : Fin 8)
  have h1 := h.2.2 i (1 : Fin 8)
  have h2 := h.2.2 i (2 : Fin 8)
  have h3 := h.2.2 i (3 : Fin 8)
  have h4 := h.2.2 i (4 : Fin 8)
  have h5 := h.2.2 i (5 : Fin 8)
  have h6 := h.2.2 i (6 : Fin 8)
  have h7 := h.2.2 i (7 : Fin 8)
  have h0' : read (byteAddress base (BitVec.ofNat 64 i.val)) = some (byteOf words[i] 0) := by simpa using h0
  unfold readLittleEndian
  rw [h0']
  simp only [Option.bind_some]
  have h1' : read (byteAddress base (BitVec.ofNat 64 i.val) + 1) = some (byteOf words[i] 1) := by simpa using h1
  rw [h1']
  simp only [Option.bind_some]
  have h2' : read (byteAddress base (BitVec.ofNat 64 i.val) + 2) = some (byteOf words[i] 2) := by simpa using h2
  rw [h2']
  simp only [Option.bind_some]
  have h3' : read (byteAddress base (BitVec.ofNat 64 i.val) + 3) = some (byteOf words[i] 3) := by simpa using h3
  rw [h3']
  simp only [Option.bind_some]
  have h4' : read (byteAddress base (BitVec.ofNat 64 i.val) + 4) = some (byteOf words[i] 4) := by simpa using h4
  rw [h4']
  simp only [Option.bind_some]
  have h5' : read (byteAddress base (BitVec.ofNat 64 i.val) + 5) = some (byteOf words[i] 5) := by simpa using h5
  rw [h5']
  simp only [Option.bind_some]
  have h6' : read (byteAddress base (BitVec.ofNat 64 i.val) + 6) = some (byteOf words[i] 6) := by simpa using h6
  rw [h6']
  simp only [Option.bind_some]
  have h7' : read (byteAddress base (BitVec.ofNat 64 i.val) + 7) = some (byteOf words[i] 7) := by simpa using h7
  rw [h7']
  simp [littleEndian_reconstruct]

theorem byteAdmission_iff {read : BitVec 64 → Option (BitVec 8)}
    {base len : BitVec 64} {words : List K}
    (hlen : len.toNat = words.length) (h : ByteSlice read base words) :
    wordAdmission (readLittleEndian read) base len ↔
      ∃ p : LeanIsaProgram, LeanVM.bytecodeWords p = words :=
  wordAdmission_iff hlen (byteSlice_wordSlice h)

/-- Each of the eight byte addresses is exact and inside the mapped slice. -/
theorem individualByte_exact {base index : BitVec 64} {len : Nat}
    (hmap : base.toNat + 8*len ≤ 2^64) (hi : index.toNat < len) (j : Fin 8) :
    (byteAddress base index + BitVec.ofNat 64 j.val).toNat =
      base.toNat + 8*index.toNat + j.val ∧
    (byteAddress base index + BitVec.ofNat 64 j.val).toNat < base.toNat + 8*len := by
  obtain ⟨ha,hb⟩ := byteAddress_exact hmap hi
  rw [BitVec.toNat_add,ha,BitVec.toNat_ofNat,
    Nat.mod_eq_of_lt (by omega : j.val < 2^64),
    Nat.mod_eq_of_lt (by omega : base.toNat + 8*index.toNat + j.val < 2^64)]
  exact ⟨rfl,by omega⟩

/-- Frame disjointness for caller input and the guard's 56-byte stack frame
(24 bytes saved registers plus 32 bytes local storage). This premise excludes
the call return slot and callee's stack, which need their own contracts. -/
theorem frame_input_disjoint (base len rsp a b : Nat)
    (hframe : 56 ≤ rsp)
    (hdisj : base + 8*len ≤ rsp-56 ∨ rsp ≤ base)
    (ha : base ≤ a ∧ a < base + 8*len)
    (hb : rsp-56 ≤ b ∧ b < rsp) : a ≠ b := by omega

/-- Natural-number projection of the native shared tail, with call at 0x66
abstracted to check. The failure path uses SETAE(pc,n), exactly as compiled.
Fuel exhaustion is a distinct outcome. -/
def rootTail (check : Nat → Bool) (n pc : Nat) : Nat → Option Bool
  | 0 => none
  | fuel+1 =>
    if check pc then
      if pc+1 = n then some true else rootTail check n (pc+1) fuel
    else some (decide (n ≤ pc))

theorem rootTail_exact (check : Nat → Bool) (n pc count : Nat)
    (hn : pc + count = n) (hp : 0 < count) :
    rootTail check n pc count = some (scanRows check pc count) := by
  induction count generalizing pc with
  | zero => omega
  | succ count ih =>
    rw [rootTail,scanRows]
    cases hc : check pc
    · have hlt : ¬ n ≤ pc := by omega
      simp [hlt]
    · by_cases he : pc+1=n
      · have hz : count=0 := by omega
        subst count
        simp [he,scanRows]
      · have hp' : 0 < count := by omega
        have hn' : pc+1+count=n := by omega
        simp [he,ih (pc+1) hn' hp']

theorem rootTail_accept_iff (check : Nat → Bool) (n : Nat) (hn : 0<n) :
    rootTail check n 0 n = some true ↔ ∀ i : Nat, i<n → check i = true := by
  rw [rootTail_exact check n 0 n (by omega) hn]
  simpa using scanRows_iff check 0 n

/-- Native counter increment remains exact under the supported shape cap. -/
theorem rootCounter_inc {pc n : BitVec 64} (hpc : pc.toNat < n.toNat)
    (hn : n.toNat ≤ 2^30) :
    (pc+1).toNat = pc.toNat+1 ∧ (pc+1).toNat ≤ n.toNat := by
  rw [BitVec.toNat_add]
  change (pc.toNat+1)%2^64 = pc.toNat+1 ∧ (pc.toNat+1)%2^64 ≤ n.toNat
  rw [Nat.mod_eq_of_lt (by omega : pc.toNat+1 < 2^64)]
  exact ⟨rfl,by omega⟩

end LeanVM.Arithmetization.Research
#print axioms LeanVM.Arithmetization.Research.byteOf_toNat
#print axioms LeanVM.Arithmetization.Research.littleEndian_reconstruct
#print axioms LeanVM.Arithmetization.Research.byteSlice_wordSlice
#print axioms LeanVM.Arithmetization.Research.byteAdmission_iff
#print axioms LeanVM.Arithmetization.Research.individualByte_exact
#print axioms LeanVM.Arithmetization.Research.frame_input_disjoint
#print axioms LeanVM.Arithmetization.Research.rootTail_exact
#print axioms LeanVM.Arithmetization.Research.rootTail_accept_iff
#print axioms LeanVM.Arithmetization.Research.rootCounter_inc
