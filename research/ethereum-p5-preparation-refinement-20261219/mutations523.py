"""Change one MIR operation at a time in memory, then lower again."""
from lower523 import Lower, ROOT, require

# name, body, block, old, new, one exposing input
tests = [
    ("LostClaim", "call", 11, "goto -> bb1", "goto -> bb24", "3 3 0 1 false"),
    ("LostQueue", "call", 20, "goto -> bb1", "goto -> bb24", "1 1 0 1 false"),
    ("LostReload", "call", 23, "_4 = move _47", "_4 = const 5_u32", "5 2 0 1 false"),
    ("LostWait", "call", 16, "otherwise: bb21", "otherwise: bb22", "5 2 0 1 false"),
    ("Unwind", "call", 13, "unwind: bb25", "unwind: bb26", "2 0 2 5 true"),
    ("Wake", "drop", 1, "otherwise: bb2", "otherwise: bb3", "2 0 0 5 true"),
    ("Release", "drop", 0, "Ordering::Release", "Ordering::Relaxed", "3 0 0 1 true"),
    ("Acquire", "call", 22, "Ordering::Acquire", "Ordering::Relaxed", "5 1 0 1 false"),
    ("FailureOrder", "call", 18, "Ordering::Acquire", "Ordering::Relaxed", "1 2 0 1 false"),
    ("FalseCompletion", "call", 12, "const pinned::POISONED }", "const pinned::COMPLETE }",
     "2 0 2 1 true"),
]

print("""import Simulation523
namespace P523
set_option maxRecDepth 8192
set_option maxHeartbeats 8000000
def checkOne (origin : Nat) (s : Option Segment) :=
  checked false (s.map (fun v => ⟨origin,v⟩))""")
for name,body,block,old,new,inputs in tests:
    lower=Lower(ROOT/"fast.mir",False)
    lines=getattr(lower,body)[block]
    i,=[j for j,s in enumerate(lines) if old in s]
    require(lines[i].count(old)==1,name)
    lines[i]=lines[i].replace(old,new)
    mutant=lower.transfer()
    origin=inputs.split()[0]
    print(f"""def mut{name} (word reply mode prior : Nat) (won : Bool) : Option Segment :=
  {mutant}
theorem reject{name} :
    checkOne {origin} (fastMir {inputs}) = true ∧
    (mut{name} {inputs}).isSome = true ∧
    checkOne {origin} (mut{name} {inputs}) = false := by decide +kernel
#print axioms reject{name}""")
print("end P523")
