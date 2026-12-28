import Frame532

namespace NativeRustcX64.Image533
open Std.ExtHashMap
set_option maxHeartbeats 3000000
set_option maxRecDepth 8192

-- The two observed entries in run 52275979393 share these addresses.
abbrev bottom := 140736745938856#64
abbrev sp := 140736745957624#64
abbrev first := 140737340916760#64
abbrev second := 140737340916768#64
def ret : List UInt8 := [53,24,195,246,255,127,0,0]
def setBytes : List UInt8 := [224,108,196,246,255,127,0,0]
def copyBytes : List UInt8 := [128,108,196,246,255,127,0,0]

@[instance_reducible] def slots (base : Labels) : Labels where
  label l := if l = "memcpy" then Int64.ofBitVec 140737333456000#64
    else if l = "memset" then Int64.ofBitVec 140737333456096#64 else base.label l
  gotSlot l := if l = "memcpy" then Int64.ofBitVec second
    else if l = "memset" then Int64.ofBitVec first else base.gotSlot l

def build (seed : MachineData) (frame : Vector UInt8 18768) : MachineData :=
  { seed with
    regs := {seed.regs with rsp := 140736745957624, rdi := 140736745957656}
    df := false
    dmem := Mem.storeBytes
      (Mem.storeBytes seed.dmem bottom (frame.toList ++ ret))
      first (setBytes ++ copyBytes) }

theorem stored (m : DataMem) (a : BitVec 64) (bs : List UInt8)
    (len : bs.length ≤ 2^64) (i : Nat) (lt : i < bs.length) :
    (Mem.storeBytes m a bs).get? (a + BitVec.ofNat 64 i) = some bs[i] := by
  have eq := get?_At_idx bs a i (by omega) len
  rw [get?_eq_getElem?,List.getElem?_eq_getElem lt] at eq
  simp [Mem.storeBytes,get?_eq_getElem?,union_eq,getElem?_union,eq]

theorem outside (m : DataMem) (a p : BitVec 64) (bs : List UInt8)
    (len : bs.length ≤ (p-a).toNat) :
    (Mem.storeBytes m a bs).get? p = m.get? p := by
  have hi := (p-a).isLt
  have eq := get?_At bs a p (by omega)
  rw [List.getElem?_eq_none len] at eq
  simp [Mem.storeBytes,get?_eq_getElem?,union_eq,getElem?_union,eq]

variable (seed : MachineData) (frame : Vector UInt8 18768)

theorem frameBytes : BytesAt (build seed frame).dmem bottom (frame.toList ++ ret) := by
  intro i hi
  have size : (frame.toList ++ ret).length = 18776 := by simp [ret]
  have far : (setBytes ++ copyBytes).length ≤
      (bottom + BitVec.ofNat 64 i - first).toNat := by
    have low : (bottom + BitVec.ofNat 64 i).toNat = 140736745938856 + i := by
      rw [BitVec.toNat_add,BitVec.toNat_ofNat,BitVec.toNat_ofNat,Nat.mod_eq_of_lt (by omega : i < 2^64)]
      change (140736745938856 + i) % 2^64 = _
      exact Nat.mod_eq_of_lt (by omega)
    rw [BitVec.toNat_sub,low]
    change 16 ≤ (2^64 - 140737340916760 + (140736745938856 + i)) % 2^64
    omega
  unfold build
  exact (outside _ _ _ _ far).trans (stored _ _ _ (by omega) i hi)

theorem mapped : Mapped (build seed frame).dmem bottom 18776 := by
  intro i hi
  rw [frameBytes seed frame i (by simpa [ret] using hi)]
  rfl

theorem returnSlot : BytesAt (build seed frame).dmem sp ret := by
  intro i hi
  have eq := frameBytes seed frame (18768+i) (by simp [ret] at hi ⊢; omega)
  have addr : bottom + BitVec.ofNat 64 (18768+i) = sp + BitVec.ofNat 64 i := by
    rw [BitVec.ofNat_add,← BitVec.add_assoc]
    rfl
  rw [addr,List.getElem_append_right (by simp)] at eq
  simpa using eq

theorem both : BytesAt (build seed frame).dmem first (setBytes ++ copyBytes) :=
  fun i hi => stored _ _ _ (by decide) i hi

theorem setSlot : BytesAt (build seed frame).dmem first setBytes := by
  intro i hi
  have eq := both seed frame i (by simp [setBytes,copyBytes] at hi ⊢; omega)
  rw [List.getElem_append_left hi] at eq
  exact eq

theorem copySlot : BytesAt (build seed frame).dmem second copyBytes := by
  intro i hi
  have eq := both seed frame (8+i) (by simp [setBytes,copyBytes] at hi ⊢; omega)
  have addr : first + BitVec.ofNat 64 (8+i) = second + BitVec.ofNat 64 i := by
    rw [BitVec.ofNat_add,← BitVec.add_assoc]
    rfl
  rw [addr,List.getElem_append_right (by change 8 ≤ 8+i; omega)] at eq
  simpa [setBytes] using eq

def Ready (base : Labels) : Prop :=
  letI := slots base
  let m := build seed frame
  StackOk m 18768 ∧ BytesAt m.dmem (rspOf m) ret ∧
  GotAt m 18768 Frame532.Entry0.areas ["memcpy","memset"] ∧
  GotAt m 18768 Frame532.Entry1.areas ["memcpy","memset"]

theorem ready (base : Labels) : Ready seed frame base := by
  have a := @Frame532.Entry0.realize (slots base) (build seed frame) rfl
    (mapped seed frame) rfl rfl rfl rfl (copySlot seed frame) (setSlot seed frame)
  have b := @Frame532.Entry1.realize (slots base) (build seed frame) rfl
    (mapped seed frame) rfl rfl rfl rfl (copySlot seed frame) (setSlot seed frame)
  exact ⟨a.1,returnSlot seed frame,a.2,b.2⟩

theorem seedPreserved (p : BitVec 64) (stk : 18776 ≤ (p-bottom).toNat)
    (got : 16 ≤ (p-first).toNat) :
    (build seed frame).dmem.get? p = seed.dmem.get? p := by
  unfold build
  exact (outside _ first p (setBytes ++ copyBytes) got).trans
    (outside _ bottom p (frame.toList ++ ret) (by simpa [ret] using stk))

#print axioms seedPreserved
#print axioms stored
#print axioms outside
#print axioms frameBytes
#print axioms mapped
#print axioms returnSlot
#print axioms both
#print axioms setSlot
#print axioms copySlot
#print axioms ready
end NativeRustcX64.Image533
