import Execution531
import VmAsm.X64

namespace Execution531

theorem staged_x64 : Composed :=
  compose NativeRustcVmX64.VmVerifier.verify_correct

#print axioms NativeRustcVmX64.VmVerifier.verify_correct
#print axioms staged_x64
end Execution531
