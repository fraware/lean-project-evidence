import NativeRustcVmX64.Top.Assembly
import Outer536
import Host534

namespace NativeRustcVmX64.Top.Verify
open NativeRustcX64 NativeRustcX64.Sym.Order536 NativeRustcVmX64.Placement
open VmAsm.Statement.X64
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Upstream placement selects the ingested function and proves all three
-- callee specifications. No callee postcondition or route is supplied here.
theorem ordered536 [Host] (hp : AllPlaced) (a : NativeRustcVm.Region)
    (bytes : List UInt8) (m : MachineData) (pre : VerifyPre a bytes m) :
    walk (itinerary536 (Classical.choose (hp 124 (by decide))) a bytes m)
      (endpoint536 bytes m) ⟨m, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩ :=
  verify_spec536 (placed_Verify hp) (Assembly.seed hp) (Assembly.memcpy hp)
    (Assembly.verifyExecution hp) a bytes m pre

-- Regression check against the unmodified upstream contract.
theorem recover536 [Host] (hp : AllPlaced) (a : NativeRustcVm.Region) (bytes : List UInt8) :
    Spec (Labels.label NativeRustcVmX64.Vm.Verify.entryLabel) (VerifyPre a bytes)
      (VerifyPost bytes) := by
  intro m pre
  exact erase (ordered536 hp a bytes m pre)

open NativeRustcX64.BinaryBridge VmAsm.Statement.BinaryX64

-- Select the actual host using the same structured relocation test as P5.34.
-- VerifyPre is the internal verifier's precondition, prior to b0.
theorem nestedOrdered536 [Host] (hp : AllPlaced) :
    ∃ k ks, Placed NativeRustcVmX64.Vm.Verify.code k ∧ Placed NativeRustcVmX64.Vm.Seed.code ks ∧
    ∀ a bytes m, VerifyPre a bytes m →
      walk (full536 k ks a bytes m) (endpoint536 bytes m)
        ⟨m, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩ := by
  refine ⟨_,_,placed_Verify hp,placed_Seed hp,?_⟩
  exact fullPath536 (placed_Verify hp)
    (Seed.seedPath536 (placed_Seed hp) (Assembly.memset hp) (Assembly.keccakF hp) (Assembly.memcpy hp))
    (Assembly.memcpy hp) (Assembly.verifyExecution hp)

def onHost536 [Host] : Prop :=
  ∃ k ks, Placed NativeRustcVmX64.Vm.Verify.code k ∧ Placed NativeRustcVmX64.Vm.Seed.code ks ∧
    ∀ a bytes m, VerifyPre a bytes m →
      walk (full536 k ks a bytes m) (endpoint536 bytes m)
        ⟨m, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩

theorem relocated536 (l : X64ElfLayout) (bias : Nat)
    (ok : (Host534.relocate l bias).structuralOk vmX64ElfSpec = true) :
    @onHost536 (Host534.readyHost (Host534.relocate l bias) ok) := by
  let host : Host := Host534.readyHost (Host534.relocate l bias) ok
  have hp : AllPlaced :=
    (X64ElfLayout.structuralOk_layout vmX64ElfSpec (Host534.relocate l bias) ok).1
  exact nestedOrdered536 hp

#print axioms nestedOrdered536
#print axioms ordered536
#print axioms recover536
#print axioms relocated536
end NativeRustcVmX64.Top.Verify

namespace NativeRustcVmX64.Top.Leanvm
open NativeRustcX64 NativeRustcX64.Sym.Order536 NativeRustcVmX64.Placement VmAsm.Statement.X64
open NativeVm
open NativeRustcVm.Top (Checks)
open NativeRustcX64.BinaryBridge VmAsm.Statement.BinaryX64
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

def publicPath536 [Host] : Prop :=
  ∃ k kv ks, Placed NativeRustcVmX64.Vm.LeanvmVerify.code k ∧
    Placed NativeRustcVmX64.Vm.Verify.code kv ∧ Placed NativeRustcVmX64.Vm.Seed.code ks ∧
    ∀ (a : NativeVm.Entry.Areas) (bytes : List UInt8) (words : List UInt64)
      (pub : Vector UInt64 4) (m0 : MachineData), LeanvmVerifyPre a bytes words pub m0 →
    Eventually (step1 Host.exe) (if Checks a bytes.length words.length then
      (if words.length < 5 then Fin a m0 0 else inside536 k kv ks a bytes words pub m0)
      else Fin a m0 0) ⟨m0, Labels.label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩

theorem public536 [Host] (hp : AllPlaced) : publicPath536 := by
  obtain ⟨kv,ks,pv,ps,inner⟩ := Verify.nestedOrdered536 hp
  exact ⟨_,kv,ks,placed_LeanvmVerify hp,pv,ps,
    outer536 (kv := kv) (ks := ks) (placed_LeanvmVerify hp) inner⟩

theorem loaded536 (l : X64ElfLayout) (bias : Nat)
    (ok : (Host534.relocate l bias).structuralOk vmX64ElfSpec = true) :
    @publicPath536 (Host534.readyHost (Host534.relocate l bias) ok) := by
  let host : Host := Host534.readyHost (Host534.relocate l bias) ok
  have hp : AllPlaced :=
    (X64ElfLayout.structuralOk_layout vmX64ElfSpec (Host534.relocate l bias) ok).1
  exact public536 hp

-- Recover the ordinary public contract by eliminating all thirteen checkpoints.
theorem forget536 [Host] (route : publicPath536) (a : NativeVm.Entry.Areas)
    (bytes : List UInt8) (words : List UInt64) (pub : Vector UInt64 4) :
    Spec (Labels.label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel)
      (LeanvmVerifyPre a bytes words pub) (LeanvmVerifyPost a bytes words pub) := by
  intro m0 pre
  obtain ⟨k,kv,ks,_,_,_,run⟩ := route
  have path := run a bytes words pub m0 pre
  suffices h : Eventually (step1 Host.exe) (Fin a m0 (if Checks a bytes.length words.length then
      (if Model.verify words pub bytes then 1 else 0) else 0))
      ⟨m0, Labels.label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ from
    Eventually.mono h fun st ⟨h1,h2,h3,h4,h5⟩ ↦ ⟨h1,h2,h3,h4,h5⟩
  by_cases hc : Checks a bytes.length words.length
  · rw [ite_eq_left hc] at path ⊢
    by_cases hw : words.length < 5
    · rw [ite_eq_left hw] at path
      rw [verify_short hw]
      exact path
    rw [ite_eq_right hw] at path
    exact Eventually.bind path fun _ hu =>
      Eventually.bind (NativeRustcX64.Sym.Order536.erase hu.2.2.2) fun _ hv => hv.2
  rw [ite_eq_right hc] at path ⊢
  exact path

#print axioms public536
#print axioms loaded536
#print axioms forget536
end NativeRustcVmX64.Top.Leanvm

namespace NativeRustcVmX64.VmVerifier
set_option linter.concreteInstances false

open NativeRustcX64 NativeVm NativeRustcVm NativeRustcVm.Top

-- Same hypotheses and endpoint as upstream asm_correct. Derive the endpoint
-- by forgetting the ordered checkpoints, with no second execution premise.
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
theorem canonical536 [Host] (route : NativeRustcVmX64.Top.Leanvm.publicPath536)
    {bytes : List UInt8} {bytecode : List UInt64} {pub : Vector UInt64 4}
    {a : NativeVm.Entry.Areas} {m : MachineData}
    (hin : NativeVm.Entry.EntryPre m.dmem (ctxOf m) a bytes (Model.prepare bytecode) pub)
    (hbc : bytecode.length < 2 ^ 64)
    (hstack : StackOk m leanvmVerifyStack) (hrod : RodataAt m leanvmVerifyStack)
    (hapS : ApartFrom (entryRegions (ctxOf m) a bytes.length (Model.prepare bytecode).length)
      (stackBelow m leanvmVerifyStack) (leanvmVerifyStack + 8))
    (hapR : ∀ r ∈ entryRegions (ctxOf m) a bytes.length (Model.prepare bytecode).length,
      0 < r.size → RodataApart r.addr r.size)
    (hgot : GotAt m leanvmVerifyStack
      ((entryRegions (ctxOf m) a bytes.length (Model.prepare bytecode).length).map
        (fun r ↦ (r.addr, r.size)) ++ rodataAreas) ["memcpy", "memset"]) :
    Eventually (step1 Host.exe) (fun st ↦ st.pc = retOf m ∧ rspOf st.data = rspOf m + 8#64 ∧
      reg st.data .rax = (if Checks a bytes.length (Model.prepare bytecode).length
        then verdictWord bytes bytecode pub else 0).toBitVec ∧
      NativeRustcVm.SameOutside m.dmem st.data.dmem
        (InAny [⟨a.work.toBitVec, workAreaBytes⟩, frameR m leanvmVerifyStack]) ∧
      Saved m st.data) ⟨m, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  refine Eventually.mono (NativeRustcVmX64.Top.Leanvm.forget536 route a bytes (Model.prepare bytecode) pub m
    ⟨hstack, hrod, hin, hapS, hapR, hgot⟩) fun st ⟨h1, h2, h3, h4, h5⟩ ↦ ⟨h1, h2, ?_, h4, h5⟩
  rw [h3, Equiv.verify_eq bytecode pub bytes hbc]
  rfl

#print axioms canonical536

end NativeRustcVmX64.VmVerifier

namespace NativeRustcVmX64.VmVerifier
set_option linter.concreteInstances false
open NativeRustcX64 NativeVm NativeRustcVm NativeRustcVm.Top
open NativeRustcX64.BinaryBridge VmAsm.Statement.BinaryX64 VmAsm.Statement.X64
open NativeRustcVmX64.Top.Leanvm (publicPath536 public536 loaded536)
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Instantiate the ordered proof on one host. The boolean test uses exactly
-- the memory and context register of the state that starts the execution.
theorem checked536 [Host] (route : publicPath536)
    {bytes : Array UInt8} {words : Array UInt64} {bytecode : List UInt64}
    {pub : Vector UInt64 4} {a : NativeVm.Entry.Areas} {m : MachineData}
    (entry : NativeVm.Entry.Check534.check m.dmem (ctxOf m) a bytes words pub = true)
    (prepared : words.toList = Model.prepare bytecode) (hbc : bytecode.length < 2 ^ 64)
    (hstack : StackOk m leanvmVerifyStack) (hrod : RodataAt m leanvmVerifyStack)
    (hapS : ApartFrom (entryRegions (ctxOf m) a bytes.toList.length (Model.prepare bytecode).length)
      (stackBelow m leanvmVerifyStack) (leanvmVerifyStack + 8))
    (hapR : ∀ r ∈ entryRegions (ctxOf m) a bytes.toList.length (Model.prepare bytecode).length,
      0 < r.size → RodataApart r.addr r.size)
    (hgot : GotAt m leanvmVerifyStack
      ((entryRegions (ctxOf m) a bytes.toList.length (Model.prepare bytecode).length).map
        (fun r ↦ (r.addr, r.size)) ++ rodataAreas) ["memcpy", "memset"]) :
    Eventually (step1 Host.exe) (fun st ↦ st.pc = retOf m ∧ rspOf st.data = rspOf m + 8#64 ∧
      reg st.data .rax = (if Checks a bytes.toList.length (Model.prepare bytecode).length
        then verdictWord bytes.toList bytecode pub else 0).toBitVec ∧
      NativeRustcVm.SameOutside m.dmem st.data.dmem
        (InAny [⟨a.work.toBitVec, workAreaBytes⟩, frameR m leanvmVerifyStack]) ∧
      Saved m st.data) ⟨m, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ :=
 by
  have hin := NativeVm.Entry.Check534.sound entry
  rw [prepared] at hin
  exact canonical536 route hin hbc hstack hrod hapS hapR hgot

-- The linked-image checker and relocation check select two hosts. Either
-- supplies the route premise above for its own platform facts.
theorem linked536 {elf : ByteArray} {l : X64ElfLayout} {bias : Nat}
    (linked : checkLinkedElfX64 vmX64ElfSpec elf Host534.hints = .ok l)
    (placedLayout : (Host534.relocate l bias).structuralOk vmX64ElfSpec = true) :
    @publicPath536 (Host534.readyHost l (verifyX64Elf_structuralOk (checkLinkedElfX64_verify linked))) ∧
    @publicPath536 (Host534.readyHost (Host534.relocate l bias) placedLayout) := by
  have raw := verifyX64Elf_layout vmX64ElfSpec elf l (checkLinkedElfX64_verify linked)
  let host : Host := Host534.readyHost l (verifyX64Elf_structuralOk (checkLinkedElfX64_verify linked))
  exact ⟨public536 raw.1, loaded536 l bias placedLayout⟩

#print axioms checked536
#print axioms linked536
end NativeRustcVmX64.VmVerifier
