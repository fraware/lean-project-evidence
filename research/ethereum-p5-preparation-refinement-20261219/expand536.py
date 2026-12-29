"""Expand the seed call in the generated ordered proof. Input drift fails closed."""
from pathlib import Path
import sys

seed = Path(sys.argv[1]).read_text()
verify = Path(sys.argv[2]).read_text()


def once(s, old, new):
    if s.count(old) != 1:
        raise ValueError(f"source drift: {old!r}")
    return s.replace(old, new)


print("""import Generated536
namespace NativeRustcVmX64.Top.Seed
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.Seed NativeRustcVmX64.Transcript
open NativeRustcVm.Transcript NativeRustcVmX64.Top NativeVm.Model LeanVM.Semantics LeanVM.Parameters
open NativeRustcX64.Sym.Order536
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384
variable [Host] {k : Nat}

abbrev nested536 (k : Nat) : List Leg :=
  [blockAt 224 (k+b0Offset) b0 entryS (.call NativeRustcVmX64.Vm.Memset.entryLabel),
   invoke NativeRustcVmX64.Vm.Memset.entryLabel (Host.addrOf (k+b0Offset+b0.length)) MemsetPre MemsetPost,
   blockAt 224 (k+b1Offset) b1 pubS (.call NativeRustcVmX64.Vm.KeccakF.entryLabel),
   invoke NativeRustcVmX64.Vm.KeccakF.entryLabel (Host.addrOf (k+b1Offset+b1.length)) KeccakFPre KeccakFPost,
   blockAt 224 (k+b2Offset) b2 (gotS "memcpy") (.call NativeRustcVmX64.Vm.Memcpy.entryLabel),
   invoke NativeRustcVmX64.Vm.Memcpy.entryLabel (Host.addrOf (k+b2Offset+b2.length)) MemcpyPre MemcpyPost,
   blockAt 224 (k+b3Offset) b3 bodyS (.ret (.load 0 224 8))]

def detailed536 (k : Nat) : Prop :=
  ∀ m, SeedPre m → walk (nested536 k)
    (fun u => u.pc = retOf m ∧ rspOf u.data = rspOf m + 8#64 ∧ SeedPost m u.data)
    ⟨m, Labels.label NativeRustcVmX64.Vm.Seed.entryLabel⟩
""")

body = seed[seed.index("theorem seed_spec "):].split("\nend\n")[0]
body = once(body, "theorem seed_spec ", "theorem seedPath536 ")
body = once(body, "Spec (Labels.label NativeRustcVmX64.Vm.Seed.entryLabel) SeedPre SeedPost := by",
            "detailed536 k := by")
for i in range(4):
    index = "(.tail _ " * i + "(.head _)" + ")" * i
    proof = "(fun _ => .inr (.inr (.inl ⟨by unfold P533.group2; exact "+index+",fun _ h => h⟩)))"
    marker = f"(b{i}_in_code.trans"
    body = once(body, ("exec_at " if i else "exec_then ") + marker,
                "runAt (cap := 224) "+proof+" "+marker)
    j = 2*i+1
    cont = f"fun st{j} hm{j} hpc{j} ↦"
    body = once(body, cont, "rfl "+cont)
body = once(body, "hm0 rfl fun st1", "rfl hm0 rfl fun st1")
if body.count("refine call_then ") != 3:
    raise ValueError("unexpected seed calls")
body = body.replace("refine call_then ", "refine runCall ")
print(once(body, ".done _", "Order536.finish _"))
print("""#print axioms seedPath536
end NativeRustcVmX64.Top.Seed""")

print(verify[verify.index("namespace NativeRustcVmX64.Top.Verify"):verify.index("abbrev seed536")])
print("""
variable {ks : Nat}

abbrev enter536 (k ks : Nat) : List Leg :=
  block (k+b0Offset) b0 entryS (.call NativeRustcVmX64.Vm.Seed.entryLabel) :: Seed.nested536 ks

abbrev full536 (k ks : Nat) (a : NativeRustcVm.Region) (bytes : List UInt8)
    (m : MachineData) : List Leg :=
  enter536 k ks ++ (copy536 k ++ (setup536 k ++ (execute536 k a bytes m ++ return536 k)))

theorem count536 (k ks : Nat) (a : NativeRustcVm.Region) (bytes : List UInt8) (m : MachineData) :
    (full536 k ks a bytes m).length = 13 := rfl
""")
head = verify[verify.index("theorem stageA536 "):verify.index("#print axioms stageA536")]
tail = verify[verify.index("theorem verify_spec536 "):verify.index("#print axioms verify_spec536")]
for part in (head, tail):
    part = once(part, "(hseed : Spec (Labels.label NativeRustcVmX64.Vm.Seed.entryLabel) SeedPre SeedPost)",
                "(hseed : Seed.detailed536 ks)")
    part = once(part, "stageA536", "throughSeed536")
    if part.startswith("theorem throughSeed536"):
        part = once(part, "walk (seed536 k)", "walk (enter536 k ks)")
        part = once(part, "runCall hpc1 hseed hpre1",
                    "dive (rest := []) (steps := Seed.nested536 ks) (P := SeedPre) (Q := SeedPost) hpc1 hseed hpre1")
    else:
        part = once(part, "verify_spec536", "fullPath536")
        part = once(part, "itinerary536 k a", "full536 k ks a")
    print(part)
print("""#print axioms count536
#print axioms throughSeed536
#print axioms fullPath536
end NativeRustcVmX64.Top.Verify""")
