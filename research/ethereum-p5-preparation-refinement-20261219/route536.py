"""Specialize the pinned upstream stage proofs to the ordered Kraken route."""
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()
print("""import Order536
namespace NativeRustcVmX64.Top.Verify
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.Verify NativeRustcVmX64.Transcript
open NativeRustcVm.Transcript NativeRustcVmX64.Top NativeVm.Model
open NativeRustcVm (wordsOf wordOf)
open NativeRustcVm.Top (workAreaBytes)
open NativeRustcX64.Sym.Order536
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
variable [Host] {k : Nat}

abbrev seed536 (k : Nat) : List Leg :=
  [block (k+b0Offset) b0 entryS (.call NativeRustcVmX64.Vm.Seed.entryLabel),
   invoke NativeRustcVmX64.Vm.Seed.entryLabel (Host.addrOf (k+b0Offset+b0.length)) SeedPre SeedPost]
abbrev copy536 (k : Nat) : List Leg :=
  [block (k+b1Offset) b1 copyS (.call NativeRustcVmX64.Vm.Memcpy.entryLabel),
   invoke NativeRustcVmX64.Vm.Memcpy.entryLabel (Host.addrOf (k+b1Offset+b1.length)) MemcpyPre MemcpyPost]
abbrev setup536 (k : Nat) : List Leg :=
  [block (k+b2Offset) b2 bodyS (.call NativeRustcVmX64.Vm.VerifyExecution.entryLabel)]
abbrev execute536 (k : Nat) (a : NativeRustcVm.Region) (bytes : List UInt8)
    (m : MachineData) : List Leg :=
  let s := start (progE m) (pubOf m) bytes
  [invoke NativeRustcVmX64.Vm.VerifyExecution.entryLabel
    (Host.addrOf (k+b2Offset+b2.length)) (VerifyExecutionPre a s) (VerifyExecutionPost a s)]
abbrev return536 (k : Nat) : List Leg :=
  [block (k+b3Offset) b3 bodyS (.ret (.load 0 1056 8))]
abbrev itinerary536 (k : Nat) (a : NativeRustcVm.Region) (bytes : List UInt8)
    (m : MachineData) : List Leg :=
  seed536 k ++ (copy536 k ++ (setup536 k ++ (execute536 k a bytes m ++ return536 k)))

def endpoint536 (bytes : List UInt8) (m : MachineData) (u : MachineState) :=
  u.pc = retOf m ∧ rspOf u.data = rspOf m + 8#64 ∧ VerifyPost bytes m u.data
""")

def replace_once(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"source drift: {old!r}")
    return text.replace(old, new)

def member(i):
    index = "(.tail _ " * i + "(.head _)" + ")" * i
    return "(cap := 1056) (fun _ => .inl ⟨by unfold P533.group0; exact "+index+",fun _ h => h⟩)"

# The generated proofs reuse the upstream arithmetic, callee preconditions,
# frame and postcondition proofs. Every transfer uses a stronger eliminator.
names = ["stageA", "stageCopy", "stageB1", "stageB2", "verify_spec"]
legs = ["seed536 k", "copy536 k", "setup536 k", "execute536 k a bytes m0"]
for i,name in enumerate(names):
    body = source[source.index("theorem "+name+" " if name != "stageB2" else "theorem stageB2\n"):]
    body = body.split("\n/--")[0].split("\nend\n")[0]
    body = replace_once(body, "theorem "+name, "theorem "+name+"536")
    if i < 4:
        body = replace_once(body, "Eventually (step1 Host.exe)", "walk ("+legs[i]+")")
    else:
        body = replace_once(body, """Spec (Labels.label NativeRustcVmX64.Vm.Verify.entryLabel) (VerifyPre a bytes)
      (VerifyPost bytes)""", """∀ m0, VerifyPre a bytes m0 →
      walk (itinerary536 k a bytes m0) (endpoint536 bytes m0)
        ⟨m0, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩""")
        suffix = "return536 k"
        for j in reversed(range(4)):
            body = replace_once(body, "Eventually.bind ("+names[j]+" ",
                "chain (ys := "+suffix+") ("+names[j]+"536 ")
            suffix = "("+legs[j]+" ++ "+suffix+")"
        body = replace_once(body, "intro m0 hpre", "intro m0 hpre\n  unfold endpoint536")
    if i in (0,1,2,4):
        b = min(i,3)
        body = replace_once(body, "refine exec_then " if b == 0 else "refine exec_at ",
            "refine runAt "+member(b)+" ")
        if b == 0:
            body = replace_once(body, "exit_b0 hwf0 (fun _ _ ↦ rfl)", "exit_b0 hwf0 (fun _ _ ↦ rfl) rfl")
        index = [1,1,3,5][b]
        target = f"fun st{index} hm{index} hpc{index} ↦"
        body = replace_once(body, target, "rfl "+target)
    if i in (0,1,3):
        body = replace_once(body, "refine call_then ", "refine runCall ")
    body = replace_once(body, ".done _", "Order536.finish _")
    print(body)
    print("#print axioms "+name+"536")
print("end NativeRustcVmX64.Top.Verify")
