"""Cross-check a serialized Rust replay. Ranks are outputs only.

The P527 diagnostic mutex serializes the word operations. Under *that*
condition we may identify a source by the preceding write occurrence.
Never apply this rule to arbitrary concurrent observations.
"""
import json
from pathlib import Path


def clauses(mode):
    rows = [json.loads(x) for x in Path("evidence", mode + ".rows").read_text().splitlines()]
    source = 0
    inputs, expected = [], []
    for stamp, row in enumerate(rows, 1):
        tag, thread, rank, old, expected_cas, desired, _, _, _ = row
        if tag == 0:
            expr = f".load {source}"
        elif tag in (1, 2):
            success = "true" if tag == 2 else "false"
            expr = f".cas {expected_cas} {desired} {success} {source}"
        elif tag in (3, 7):
            expr = f".swap {desired}"
        elif tag in (4, 5, 6, 8, 9, 10):
            continue
        else:
            raise ValueError(f"unknown row {row}")
        inputs.append(f"({stamp},{thread},{expr})")
        expected.append(f"({stamp},{thread},{rank},{old})")
        if tag in (2, 3, 7):
            source = stamp
    if not any(row[0] == 7 for row in rows) or not any(row[0] == 3 and row[5] == 2 for row in rows):
        raise ValueError("missing error or unwind")
    print(f"def {mode}Data : List Input := [" + ",\n".join(inputs) + "]")
    print(f"theorem {mode}Replay : replay {mode}Data = some [" + ",\n".join(expected) +
          "] := by decide +kernel")
    print(f"#print axioms {mode}Replay")


print("""import Machine530
namespace Queue530
open Machine530
set_option maxHeartbeats 32000000
set_option maxRecDepth 32768
def replay (xs : List Input) :=
  (Machine530.run xs).map fun s =>
    s.rows.reverse.map fun a => (a.stamp,a.thread,a.rank,s.val a.rank)
""")
for name in ("fast", "debug"):
    clauses(name)
print("end Queue530")
