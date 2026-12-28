"""Generate inputs from thread-local logs with no cross-thread clock."""
import json
from pathlib import Path
import sys

if sys.argv[1] == "build":
    pre, _ = Path("src/replay.rs").read_text().split("// Input digits select success")
    pre = "pub use std::cell;" + pre.split("pub use std::cell;", 1)[1]
    Path("src/thread.rs").write_text(pre + Path("thread531.rs").read_text())
    sys.exit()

def fmt(tid, rows):
    items = []
    for tag, seen, old, new, won in rows:
        kind = {0: ".load", 1: f".cas {old} {new} {str(bool(won)).lower()}",
                2: f".swap {new}"}[tag]
        items.append(f"⟨{tid},{seen},{kind}⟩")
    return "[" + ",".join(items) + "]"

unique = set()
for mode in ("fast", "debug"):
    lines = Path(f"evidence/{mode}.rows").read_text().splitlines()
    if len(lines) != 24:
        raise ValueError("incomplete trial")
    for line in lines:
        left, right = json.loads(line)
        if [row[3] for row in left if row[0] == 2] != [2,2,0] or not right:
            raise ValueError("unexpected control path")
        unique.add(f"({fmt(1,left)},{fmt(2,right)})")
print("""import Sources531
open Sources531
def cases531 : List (List Obs × List Obs) := [""")
print(",\n".join(sorted(unique)))
print("""]
def main : IO Unit := do
  for (left,right) in cases531 do
    let paths := reconstruct left right
    if paths.isEmpty then throw (IO.userError "no compatible execution")
    IO.println s!"reader={right.map Obs.seen} candidates={paths.length}"
  IO.println s!"PASS 531 reconstructed {cases531.length} distinct log pairs"
""")
