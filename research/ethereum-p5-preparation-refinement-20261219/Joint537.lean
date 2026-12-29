import Platform537
import Execution537
namespace NativeRustcVmX64.Top.Leanvm
open NativeRustcX64 NativeRustcVmX64.Placement VmAsm.Statement.X64
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Reconstruct the public path using the branch-sensitive proof for the call.
theorem public537 [Host] (hp : AllPlaced) : publicPath536 := by
  refine ⟨_,_,_,placed_LeanvmVerify hp,placed_Verify hp,placed_Seed hp,?_⟩
  apply outer536 (placed_LeanvmVerify hp)
  exact Verify.fullPath536 (placed_Verify hp)
    (Seed.seedPath536 (placed_Seed hp) (Assembly.memset hp) (Assembly.keccakF hp) (Assembly.memcpy hp))
    (Assembly.memcpy hp) (VerifyExecution.recover537 hp)

#print axioms public537
end NativeRustcVmX64.Top.Leanvm

namespace NativeRustcVmX64.VmVerifier
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
open NativeRustcX64 NativeVm NativeRustcVm NativeRustcVm.Top VmAsm.Statement.X64

theorem snapshot537 [Host] (hp : AllPlaced)
    {bytes : Array UInt8} {bytecode : List UInt64} {pub : Vector UInt64 4}
    {a : NativeVm.Entry.Areas} {m : MachineData}
    (checked : Platform537.check m a bytes (Model.prepare bytecode).toArray pub = true)
    (hbc : bytecode.length < 2 ^ 64) :
    Eventually (step1 Host.exe) (fun st ↦ st.pc = retOf m ∧ rspOf st.data = rspOf m + 8#64 ∧
      reg st.data .rax = (if Checks a bytes.toList.length (Model.prepare bytecode).length
        then verdictWord bytes.toList bytecode pub else 0).toBitVec ∧
      NativeRustcVm.SameOutside m.dmem st.data.dmem
        (InAny [⟨a.work.toBitVec, workAreaBytes⟩, frameR m leanvmVerifyStack]) ∧
      Saved m st.data) ⟨m, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  have pre := Platform537.pre537 checked
  have e : (Model.prepare bytecode).toArray.toList = Model.prepare bytecode := by simp
  rw [e] at pre
  obtain ⟨stack,ro,entry,sep,apart,got⟩ := pre
  exact canonical536 (NativeRustcVmX64.Top.Leanvm.public537 hp) entry hbc stack ro sep apart got

#print axioms snapshot537
end NativeRustcVmX64.VmVerifier
