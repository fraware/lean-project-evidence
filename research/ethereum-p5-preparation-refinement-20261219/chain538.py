"""Rebuild all transitive assembly users of the EqKernel specification at the pinned revision."""
from pathlib import Path
import re

base = Path("NativeRustcVmX64/Top/Assembly")
order = "Base Sumcheck Layout Ring Openings Whir Levels Tables Bus Program VerifyExecution".split()
expected = {
    "eqKernelScaled": {"eqKernel"},
    "slotWeights": {"eqKernel"},
    "firstClaim": {"eqKernel"},
    "keccakOpen": {"eqKernel", "slotWeights"},
    "verifyLayer": {"eqKernel"},
    "verifyKeccak": {"eqKernel", "firstClaim", "verifyLayer", "keccakOpen"},
    "bytecodeShare": {"eqKernel"},
    "verifyBusBalance": {"bytecodeShare"},
    "programEvaluate": {"eqKernelScaled"},
    "keccakPhase": {"verifyKeccak"},
    "verifyExecution": {"verifyBusBalance", "programEvaluate", "keccakPhase"},
}
print("""import Bind538
import Caller537
import Lean
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

namespace NativeRustcVmX64
open NativeRustcX64 NativeRustcX64.Sym
def KernelCPS538 [Host] : Prop :=
  ∀ {env : Env} {next : Int64} {st : MachineState} {q : MachineState → Prop},
    PcOk env (.call NativeRustcVmX64.Vm.EqKernel.entryLabel) next st → EqKernelPre st.data →
    (∀ v : MachineState, v.pc = next → rspOf v.data = rspOf st.data + 8#64 →
      EqKernelPost st.data v.data → Eventually (step1 Host.exe) q v) →
    Eventually (step1 Host.exe) q st

theorem call538 [Host] (hp : VmAsm.Statement.X64.AllPlaced) : KernelCPS538 := by
  intro env next st q pc pre cont
  have reached := Arrays.EqKernel.bind538 hp pre (q := q)
    (fun v h => cont v (h.1.trans pc.2) h.2.1 h.2.2)
  have same : (⟨st.data,Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel⟩ : MachineState) = st := by
    rw [← pc.1]
  rwa [same] at reached
#print axioms call538
end NativeRustcVmX64
""")
for path in ["Bus/BytecodeShare/Check","Bus/BytecodeShare","Field/EqKernelScaled"]:
    s = Path("NativeRustcVmX64",path+".lean").read_text()
    s = s[s.index("namespace NativeRustcVmX64"):]
    s = s.replace("public section","section").replace("public theorem","theorem")
    s = s.replace("(hek : EqSpec)", "(hek : KernelCPS538)").replace(
        "(hek : Spec (Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel) EqKernelPre EqKernelPost)",
        "(hek : KernelCPS538)")
    s = s.replace("call_then pc hek pre", "hek pc pre").replace("call_then hp1 hek hp1'", "hek hp1 hp1'")
    for old in ("bytecodeShare_spec","eqKernelScaled_spec","check"):
        s = s.replace("theorem "+old+" (","theorem "+old+"538 (")
    s = s.replace("exact check hp h hek", "exact check538 hp h hek")
    if path == "Field/EqKernelScaled":
        # Keep the immediate continuation through the b1 return. For the
        # whole scaled caller, instantiate upstream's checked epilogue.
        s = s[:s.index("private theorem epi (")] + "omit [Host] in\n" + s[s.index("private theorem plain_pre"):s.index("private theorem finish_levels")]
        s = s.replace("private theorem entry (", "theorem entry538 (").replace("private structure Plain ", "structure Plain538 ").replace("Plain m0", "Plain538 m0")
        s += """
theorem immediate538 (all : VmAsm.Statement.X64.AllPlaced) (hp : Placed code k)
    {m : MachineData} (pre : EqKernelScaledPre m) :
    Eventually (step1 Host.exe) (fun v ↦ v.pc = Host.addrOf (k + b1Offset) ∧ Plain538 m v.data)
      ⟨m, Host.addrOf (k + b0Offset)⟩ := entry538 hp (call538 all) pre
#print axioms immediate538
end
end NativeRustcVmX64.Field.EqKernelScaled"""
    print(s)
print("""
namespace NativeRustcVmX64.Assembly
open NativeRustcX64 NativeRustcVmX64.Placement
section
variable [Host] (hP : VmAsm.Statement.X64.AllPlaced)
include hP

theorem eqKernel538 : Spec (label NativeRustcVmX64.Vm.EqKernel.entryLabel) EqKernelPre EqKernelPost :=
  Arrays.EqKernel.kernelSpec538 hP
""")
seen = {"eqKernel"}
graph = {}
for unit in order:
    src = (base / (unit + ".lean")).read_text()
    for match in re.finditer(r"^theorem (\w+)[\s\S]*?(?=\n\ntheorem|\n\nend)", src, re.M):
        name = match[1]
        text = match[0]
        deps = set(re.findall(r"\b(\w+) hP\b",text)) & seen
        if not deps:
            continue
        graph[name] = deps
        seen.add(name)
        if name != "verifyExecution":
            for key in deps:
                text = text.replace("("+key+" hP", "("+key+"538 hP")
            if name == "bytecodeShare":
                text = text.replace("_spec (placed_", "_spec538 (placed_").replace("(eqKernel538 hP)", "(call538 hP)")
            print(text.replace("theorem "+name+" ", "theorem "+name+"538 ")+"\n")
if graph != expected:
    raise ValueError(graph)
print("""end
end NativeRustcVmX64.Assembly

namespace NativeRustcVmX64.Top.VerifyExecution
open NativeRustcX64 NativeRustcVmX64.Vm.VerifyExecution NativeRustcVmX64.Transcript
open NativeVm.Model NativeRustcVmX64.Placement VmAsm.Statement.X64
open NativeRustcVm (Region)
""")
source = Path("Execution537.lean").read_text()
text = source[source.index("theorem placed537 "):source.index("#print axioms prefixes537")]
for key in graph["verifyExecution"]:
    if text.count("Assembly."+key+" hp") != 1:
        raise ValueError(key)
    text = text.replace("Assembly."+key+" hp","Assembly."+key+"538 hp")
print(text.replace("placed537","placed538").replace("recover537","recover538"))
print("""#print axioms placed538
#print axioms recover538
end NativeRustcVmX64.Top.VerifyExecution""")
joint = Path("Joint537.lean").read_text()
print(joint[joint.index("namespace NativeRustcVmX64.Top.Leanvm"):].replace("public537","public538")
      .replace("snapshot537","snapshot538").replace("recover537","recover538"))

# Check actual references in elaborated proof terms. This is a dependency
# check, not a claim that one dynamic input visits every caller.
print("""open Lean Elab Command
private def edge538 (a b : Name) : CommandElabM Unit := do
  let .thmInfo info ← getConstInfo a | throwError "expected theorem {a}"
  unless (info.value.find? (fun e => e.isConstOf b)).isSome do
    throwError "missing dependency {a} -> {b}"
  logInfo m!"EDGE {a} -> {b}"

run_cmd do""")
def edge(a,b):
    print(f"  edge538 ``NativeRustcVmX64.{a} ``NativeRustcVmX64.{b}")
for key,deps in graph.items():
    for dep in sorted(deps):
        edge("Top.VerifyExecution.placed538" if key=="verifyExecution" else "Assembly."+key+"538",
             "call538" if key == "bytecodeShare" else "Assembly."+dep+"538")
edge("call538","Arrays.EqKernel.bind538")
edge("Assembly.eqKernel538","Arrays.EqKernel.kernelSpec538")
edge("Arrays.EqKernel.kernelSpec538","Arrays.EqKernel.bind538")
edge("Arrays.EqKernel.bind538","Arrays.EqKernel.thread538")
edge("Arrays.EqKernel.bind538","Arrays.EqKernel.loop537")
edge("Top.VerifyExecution.recover538","Top.VerifyExecution.placed538")
edge("Top.Leanvm.public538","Top.VerifyExecution.recover538")
edge("VmVerifier.snapshot538","Top.Leanvm.public538")

edge("Field.EqKernelScaled.immediate538","call538")
