"""Lift the pinned outer proof to an ordered inner call and its actual continuation."""
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()


def once(s, old, new):
    if s.count(old) != 1:
        raise ValueError(f"source drift: {old!r}")
    return s.replace(old, new)


print("import Expanded536\nimport NativeRustcVmX64.Top.Leanvm")
print(source[source.index("namespace NativeRustcVmX64.Top.Leanvm"):source.index("public section")])
print("""
open NativeRustcX64.Sym.Order536
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
variable [Host] {k kv ks : Nat}

def Inner536 (kv ks : Nat) : Prop :=
  ∀ a bytes m, VerifyPre a bytes m →
    walk (Verify.full536 kv ks a bytes m) (Verify.endpoint536 bytes m)
      ⟨m, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩

def inside536 (k kv ks : Nat) (a : NativeVm.Entry.Areas) (bytes : List UInt8)
    (words : List UInt64) (pub : Vector UInt64 4) (m0 : MachineData) (u : MachineState) : Prop :=
  u.pc = Labels.label NativeRustcVmX64.Vm.Verify.entryLabel ∧
  retOf u.data = Host.addrOf (k+b12Offset+b12.length) ∧
  VerifyPre (proofArea a bytes.length m0) bytes u.data ∧
  walk (Verify.full536 kv ks (proofArea a bytes.length m0) bytes u.data)
    (fun v => Verify.endpoint536 bytes u.data v ∧
      Eventually (step1 Host.exe) (Fin a m0 (if Model.verify words pub bytes then 1 else 0)) v) u

theorem keepPost536 {xs : List Leg} {p q : Order536.Post} {u : MachineState}
    (path : walk xs p u) (next : ∀ v, p v → q v) : walk xs (fun v => p v ∧ q v) u := by
  have h := chain (ys := []) (T := fun v => p v ∧ q v) path
    (fun v hv => Order536.finish v ⟨hv,next v hv⟩)
  rwa [List.append_nil] at h
""")

contract = """(hver : ∀ a bytes, Spec (Labels.label NativeRustcVmX64.Vm.Verify.entryLabel) (VerifyPre a bytes)
      (VerifyPost bytes))"""
inner = "(hver : Inner536 kv ks)"
result = "(if words.length < 5 then Fin a m0 0 else inside536 k kv ks a bytes words pub m0)"
guarded = "(if Checks a bytes.length words.length then "+result+" else Fin a m0 0)"
tail = source[source.index("theorem tail "):source.index("/-- **`leanvm_verify` meets")]
tail = once(tail, "theorem tail ", "theorem tail536 ")
tail = once(tail,contract,inner)
tail = once(tail,"(Fin a m0 (if Model.verify words pub bytes then 1 else 0)) st", result+" st")
tail = once(tail,"rw [verify_short h5]", "simp only [h5, ↓reduceIte]")
tail = once(tail,"  have hn5 : 5 ≤ words.length", "  simp only [h5, ↓reduceIte]\n  have hn5 : 5 ≤ words.length")
tail = once(tail, "  refine call_then hpc2 (hver _ bytes) hpre2 fun st3 hpc3 hrsp3 hpost3 ↦ ?_", """  have path := hver _ bytes _ hpre2
  have eq : (⟨st2.data, Labels.label NativeRustcVmX64.Vm.Verify.entryLabel⟩ : MachineState) = st2 := by
    rw [← hpc2.1]
  rw [eq] at path
  refine .done _ ⟨hpc2.1,hpc2.2,hpre2,keepPost536 path ?_⟩
  intro st3 result3
  obtain ⟨pc3, hrsp3, hpost3⟩ := result3
  have hpc3 := pc3.trans hpc2.2""")
print(tail)
outer = source[source.index("theorem leanvmVerify_spec "):].split("\nend\n")[0]
outer = once(outer,contract,inner)
outer = once(outer,"theorem leanvmVerify_spec ", "theorem outer536 ")
outer = once(outer, """Spec (Labels.label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel) (LeanvmVerifyPre a bytes words pub)
      (LeanvmVerifyPost a bytes words pub)""", """∀ m0, LeanvmVerifyPre a bytes words pub m0 →
    Eventually (step1 Host.exe) """+guarded+"""
      ⟨m0, Labels.label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩""")
outer = outer[:outer.index("  suffices h :")] + outer[outer.index("  have hst := hpre.1"):]
outer = once(outer, """(Fin a m0 (if Checks a bytes.length words.length then
        (if Model.verify words pub bytes then 1 else 0) else 0))""", guarded)
outer = once(outer, "exact tail hp hver", "exact tail536 hp hver")
print(outer)
print("""#print axioms keepPost536
#print axioms tail536
#print axioms outer536
end NativeRustcVmX64.Top.Leanvm""")
