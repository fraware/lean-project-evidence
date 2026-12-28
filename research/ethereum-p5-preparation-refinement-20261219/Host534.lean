import Bridge.VmAsm.Statement.BinaryX64
import Entry534

namespace Host534
open NativeRustcX64 NativeRustcX64.BinaryBridge VmAsm.Statement.BinaryX64 VmAsm.Statement.X64
open NativeVm.Entry
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192

-- Apply the same load bias to every virtual address. Instruction sizes are unchanged.
def relocate (l : X64ElfLayout) (bias : Nat) : X64ElfLayout where
  codeAddrs := l.codeAddrs.map (bias + ·)
  instrSizes := l.instrSizes
  rodataAddrs := l.rodataAddrs.map (bias + ·)
  gotAddrs := l.gotAddrs.map fun p => (p.1,bias+p.2)

@[instance_reducible] def readyHost (l : X64ElfLayout) (ok : l.structuralOk vmX64ElfSpec = true) :=
  mkX64Host vmX64ElfSpec l ok

-- The bindings use __leanvm_proved_vm_* symbols in an ELF that also
-- contains unrelated unprefixed memcpy and memset implementations.
def hints : List (String × Nat) :=
  [("leanvm_verify",0x246bd0),("memcpy",0x246c80),("memset",0x246ce0)]

theorem physical {elf : ByteArray} {l : X64ElfLayout} {bias : Nat}
    (linked : checkLinkedElfX64 vmX64ElfSpec elf hints = .ok l)
    (placedLayout : (relocate l bias).structuralOk vmX64ElfSpec = true)
    {st : MachineState} {a : Areas} {b : Array UInt8} {w : Array UInt64}
    {pub : Vector UInt64 4}
    (entry : Check534.check st.data.dmem (UInt64.ofBitVec st.data.regs.rdi.toBitVec)
      a b w pub = true) :
    let base := readyHost l (verifyX64Elf_structuralOk (checkLinkedElfX64_verify linked))
    let runtime := readyHost (relocate l bias) placedLayout
    @AllPlaced base ∧ @AllPlaced runtime ∧
    (∀ j (hj : j < vmX64ElfSpec.rodataSecs.length),
      @Labels.label (@instLabelsOfHost runtime) vmX64ElfSpec.rodataSecs[j].1 =
        Int64.ofNat ((relocate l bias).rodataAddrs.getD j 0)) ∧
    (∀ name, @Labels.gotSlot (@instLabelsOfHost runtime) name =
      Int64.ofNat (((relocate l bias).lookupGot name).getD 0)) ∧
    EntryPre st.data.dmem (UInt64.ofBitVec st.data.regs.rdi.toBitVec) a b.toList w.toList pub := by
  have raw := verifyX64Elf_layout vmX64ElfSpec elf l (checkLinkedElfX64_verify linked)
  have shifted := X64ElfLayout.structuralOk_layout vmX64ElfSpec (relocate l bias) placedLayout
  exact ⟨raw.1,shifted.1,shifted.2.1,shifted.2.2,Check534.sound entry⟩

#print axioms physical
end Host534
