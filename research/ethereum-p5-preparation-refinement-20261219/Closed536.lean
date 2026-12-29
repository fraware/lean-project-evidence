import NativeRustcVmX64.Top.Assembly
import Generated536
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
def onHost536 [Host] : Prop :=
  ∃ k, Placed NativeRustcVmX64.Vm.Verify.code k ∧
    ∀ a bytes m, VerifyPre a bytes m →
      walk (itinerary536 k a bytes m) (endpoint536 bytes m)
        ⟨m, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩

theorem relocated536 (l : X64ElfLayout) (bias : Nat)
    (ok : (Host534.relocate l bias).structuralOk vmX64ElfSpec = true) :
    @onHost536 (Host534.readyHost (Host534.relocate l bias) ok) := by
  letI : Host := Host534.readyHost (Host534.relocate l bias) ok
  have hp : AllPlaced :=
    (X64ElfLayout.structuralOk_layout vmX64ElfSpec (Host534.relocate l bias) ok).1
  exact ⟨_,placed_Verify hp,ordered536 hp⟩

#print axioms ordered536
#print axioms recover536
#print axioms relocated536
end NativeRustcVmX64.Top.Verify
