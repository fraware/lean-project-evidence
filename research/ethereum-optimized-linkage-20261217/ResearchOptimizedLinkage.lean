import ResearchOptimized
import Bridge.Elf.Binary.DecodeX64
import Bridge.Elf.ElfWitness

namespace NativeRustcX64.Sym.OptimizedFlagResearch

open NativeRustc.Binary.X64 NativeRustc.Binary.Elf64 NativeRustc.ElfWitness

set_option Elab.async false

def linkedBytes : ByteArray := ⟨#[0x48, 0x89, 0xf8, 0x48, 0xc1, 0xe8, 0x05, 0xf3, 0x48, 0x0f, 0xb8, 0xc0, 0x89, 0xf9, 0xc1, 0xe9, 0x03, 0x83, 0xe1, 0x01, 0x0f, 0xba, 0xe7, 0x04, 0x11, 0xc1, 0x89, 0xfa, 0x83, 0xe2, 0x0a, 0x31, 0xc0, 0x83, 0xfa, 0x02, 0x74, 0x17, 0x48, 0x81, 0xff, 0xff, 0x1f, 0x00, 0x00, 0x77, 0x0e, 0x83, 0xf9, 0x01, 0x75, 0x09, 0xf7, 0xd7, 0x40, 0xf6, 0xc7, 0x05, 0x0f, 0x95, 0xc0, 0xc3]⟩
def linkedBase : Nat := 4096
def linkedSizes : List Nat := [3, 4, 5, 2, 3, 3, 4, 2, 2, 3, 2, 3, 2, 7, 2, 3, 2, 2, 4, 3, 1]
def labelLookup (l : String) : Option Nat :=
  if l = ".Ldone" then some (linkedBase + 61) else none

/-- The pinned upstream byte decoder lacks the immediate BT and POPCNT forms.
The following narrow extension recognizes the exact two encodings in this artifact.
No generic new instruction-decoder soundness theorem is claimed. -/
def decodeFlagInstr (bs : ByteArray) (off pc : Nat) : Except String (Instr × Nat) :=
  if readU8 bs off == some 0xf3 && readU8 bs (off+1) == some 0x48 &&
      readU8 bs (off+2) == some 0x0f && readU8 bs (off+3) == some 0xb8 &&
      readU8 bs (off+4) == some 0xc0 then
    .ok (.regular .W64 .W64 (.popcnt (.low .rax .W64) (.low .rax .W64)), 5)
  else if readU8 bs off == some 0x0f && readU8 bs (off+1) == some 0xba &&
      readU8 bs (off+2) == some 0xe7 && readU8 bs (off+3) == some 0x04 then
    .ok (.regular .W64 .W32 (.bt (.low .rdi .W32) (.imm (.int64 4))), 4)
  else decodeX64Instr bs off pc

def matchFlagProgram (bytes : ByteArray) : Except String (List Nat) :=
  let rec go (off : Nat) : List Directive → Except String (List Nat)
    | [] => if off == bytes.size then .ok [] else .error "trailing bytes"
    | .label l :: ds =>
      if labelLookup l == some (linkedBase + off) then go off ds
      else .error "label address mismatch"
    | .instr expected :: ds => do
      let (actual, n) ← decodeFlagInstr bytes off (linkedBase + off)
      if n == 0 || off + n > bytes.size then throw "invalid instruction length"
      if !x64InstrMatches expected actual (linkedBase+off) (linkedBase+off+n)
          labelLookup (fun _ => none) then throw s!"mismatch at offset {off}"
      return n :: (← go (off+n) ds)
    | _ => .error "unexpected non-code directive"
  go 0 code

/-- The exact compiler bytes match the proved AST and all instruction sizes,
including the three relative branch targets. -/
theorem linked_match :
    (matchFlagProgram linkedBytes).toOption = some linkedSizes := by decide +kernel

/-- Explicitly distinguish upstream decoder coverage from our extension. -/
theorem original_bt_unsupported :
    (decodeX64Instr linkedBytes 20 (linkedBase+20)).toOption = none := by decide +kernel

theorem original_popcnt_unsupported :
    (decodeX64Instr linkedBytes 7 (linkedBase+7)).toOption = none := by decide +kernel

@[instance_reducible] def linkedLayout : Layout where
  start := Int64.ofNat linkedBase
  instrSize i := max 1 ((instrSizeList code linkedSizes)[i]?.getD 1)
  instrSize_pos i := by omega

def linkedSections : List (FlatSec Instr ConstExpr) :=
  [{vaddr := linkedBase, prog := code, dirSizes := instrSizeList code linkedSizes, byteLen := 62}]

@[instance_reducible] def linkedHost : Host where
  prog := code
  layout := linkedLayout
  gotSlot := fun _ => 0
  addr_determines_offset j k := by
    exact flatSecsOk_addr_determines_offset linkedLayout (.int64 0) linkedSections
      (by decide) rfl (by decide +kernel) j k

theorem linked_placed : @Placed linkedHost code 0 := by decide +kernel

theorem linked_addresses :
    @Host.addrOf linkedHost 0 = Int64.ofNat linkedBase ∧
    @Host.addrOf linkedHost 20 = Int64.ofNat (linkedBase + 61) ∧
    @Host.addrOf linkedHost 22 = Int64.ofNat (linkedBase + 62) := by decide +kernel

/-- Concrete nonvacuity witness: mapped, nonwrapping stack containing the
return address 0x8000, for any input register value. -/
def witnessMem : DataMem :=
  ((((((((({} : DataMem).insert 0x7000 0).insert 0x7001 128).insert 0x7002 0).insert 0x7003 0).insert 0x7004 0).insert 0x7005 0).insert 0x7006 0).insert 0x7007 0)

private theorem witnessByte0 : witnessMem.get? 0x7000 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte1 : witnessMem.get? 0x7001 = some 128 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte2 : witnessMem.get? 0x7002 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte3 : witnessMem.get? 0x7003 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte4 : witnessMem.get? 0x7004 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte5 : witnessMem.get? 0x7005 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte6 : witnessMem.get? 0x7006 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

private theorem witnessByte7 : witnessMem.get? 0x7007 = some 0 := by
  simp only [witnessMem, Std.ExtHashMap.get?_eq_getElem?, Std.ExtHashMap.getElem?_insert]
  decide +kernel

def witnessState (x : UInt64) : MachineData :=
  { regs := { rsp := 0x7000, rdi := x }, dmem := witnessMem }

theorem witness_stack (x : UInt64) : StackOk (witnessState x) 0 := by
  refine ⟨Nat.zero_le _, ?_, ?_⟩
  · change (0x7000 : Nat) + 8 ≤ 2 ^ 64
    decide
  · intro i hi
    change (witnessMem.get? ((0x7000 : BitVec 64) - 0#64 + BitVec.ofNat 64 i)).isSome = true
    have h : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 ∨ i = 4 ∨ i = 5 ∨ i = 6 ∨ i = 7 := by omega
    rcases h with h | h | h | h | h | h | h | h
    · subst i
      change (witnessMem.get? 0x7000).isSome = true
      rw [witnessByte0]
      rfl
    · subst i
      change (witnessMem.get? 0x7001).isSome = true
      rw [witnessByte1]
      rfl
    · subst i
      change (witnessMem.get? 0x7002).isSome = true
      rw [witnessByte2]
      rfl
    · subst i
      change (witnessMem.get? 0x7003).isSome = true
      rw [witnessByte3]
      rfl
    · subst i
      change (witnessMem.get? 0x7004).isSome = true
      rw [witnessByte4]
      rfl
    · subst i
      change (witnessMem.get? 0x7005).isSome = true
      rw [witnessByte5]
      rfl
    · subst i
      change (witnessMem.get? 0x7006).isSome = true
      rw [witnessByte6]
      rfl
    · subst i
      change (witnessMem.get? 0x7007).isSome = true
      rw [witnessByte7]
      rfl

theorem witness_return (x : UInt64) : retOf (witnessState x) = 0x8000 := by
  apply retOf_of_loadInt (x := 0x8000#64)
  change (List.mapM id [witnessMem.get? 0x7000, witnessMem.get? 0x7001, witnessMem.get? 0x7002, witnessMem.get? 0x7003, witnessMem.get? 0x7004, witnessMem.get? 0x7005, witnessMem.get? 0x7006, witnessMem.get? 0x7007]).map Int.ofBytes = some (32768 : Int)
  rw [witnessByte0, witnessByte1, witnessByte2, witnessByte3, witnessByte4, witnessByte5, witnessByte6, witnessByte7]
  decide +kernel

theorem concrete_flag_spec :
    @Spec linkedHost (@Host.addrOf linkedHost 0) (fun m => StackOk m 0)
      (fun m m' => m'.regs.get64 .rax =
        (if acceptedWord (m.regs.get64 .rdi) then 1#64 else 0#64) ∧
        m'.dmem = m.dmem ∧ Saved m m') :=
  @flag_spec linkedHost 0 linked_placed

/-- Check the actual linked ELF symbol, segment permissions, relocation
exclusion, byte identity and the instruction matcher. File IO remains
outside the kernel; linked_match certifies the literal byte sequence. -/
def checkLinked (bs : ByteArray) : Except String Unit := do
  let f ← parse bs
  if f.ehdr.eMachine != EM_X86_64 || f.ehdr.eType != ET_DYN then throw "wrong ELF type"
  let some sym := f.findSym "research_flag_optimized" | throw "missing symbol"
  if sym.value != linkedBase || sym.size != linkedBytes.size then throw "wrong symbol extent"
  if !f.isExecNonWritable sym.value sym.size then throw "not RX"
  if !f.noRelasInRange sym.value sym.size then throw "relocations in code"
  let some raw := f.vaddrToSlice sym.value sym.size | throw "missing file bytes"
  if raw.data != linkedBytes.data then throw "artifact bytes mismatch"
  let sizes ← matchFlagProgram raw
  if sizes != linkedSizes then throw "layout mismatch"

end NativeRustcX64.Sym.OptimizedFlagResearch

open NativeRustcX64.Sym.OptimizedFlagResearch

def optimizedLinkageMain (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected linked ELF path")
  let bs ← IO.FS.readBinFile file
  match checkLinked bs with
  | .error e => throw (IO.userError e)
  | .ok _ => IO.println "PASS: actual linked ELF symbol, RX, relocation exclusion, 62 exact bytes, all 21 instructions"

#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.linked_match
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.original_bt_unsupported
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.linked_placed
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.linked_addresses
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.witness_stack
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.witness_return
#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.concrete_flag_spec

#print axioms NativeRustcX64.Sym.OptimizedFlagResearch.original_popcnt_unsupported
