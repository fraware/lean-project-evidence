"""Linearize the forced-contention sample, preserving each thread's order."""
import json
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_text().splitlines()
rows = [json.loads(s[6:]) for s in lines if s.startswith("OP515 ")]
if any(len(r) != 6 or any(type(i) is not int or i < 0 for i in r) for r in rows):
    raise ValueError("malformed record")
groups = [[r for r in rows if r[0] == t] for t in range(3)]
if len(rows) != 9 or list(map(len,groups)) != [2,4,3]:
    raise ValueError(rows)
# The barrier precedes queueing. The owner observes the queue bit before
# the payload store. Both completed loads read the final swap.
a,b,c = groups
log = a + b[:2] + c[:1] + b[2:] + c[1:]
print("def ops515 : List (List Nat) :=", log)
