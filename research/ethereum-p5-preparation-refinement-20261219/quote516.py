"""Generate closed Lean goals from independent caller and debugger records."""
import ast
import re
import sys
from pathlib import Path

log = Path(sys.argv[1]).read_text()
wires = re.findall(r"^WIRE516 (\[[0-9, ]+\])$", log, re.M)
raws = re.findall(r"^RAW516 (\d+) ([0-9a-f]{160})$", log, re.M)
seals = re.findall(r"^TRACE512 enter (\d+) (0x[0-9a-f]+) (\d+)$", log, re.M)
if list(map(len,(wires,raws,seals))) != [2,2,2]:
    raise ValueError("expected two complete call records")
print("import Arena516\nopen P516 P515\nset_option maxRecDepth 8192")
for i, (line, (ctx, hexdata), (_, base, cap)) in enumerate(zip(wires,raws,seals)):
    w = ast.literal_eval(line)
    if len(w) != 10 or any(type(a) is not int or not 0 <= a < 2**64 for a in w):
        raise ValueError("malformed typed context")
    data = bytes.fromhex(hexdata)
    raw = [list(data[j:j+8]) for j in range(0,80,8)]
    print(f"def words{i} : List UInt64 := {w}")
    print(f"def bytes{i} : List (List UInt8) := {raw}")
    print(f"theorem captured{i} : words{i}.map octets = bytes{i} ∧")
    print(f"    Good {ctx} {w[0]} {w[1]} {w[2]} {cap} {w[8]} {w[9]} ∧")
    print(f"    ({w[2]} : Nat) = {int(base,16)} ∧ ({w[3]} : Nat) ≤ {cap} := by decide +kernel")
    print(f"#print axioms captured{i}")
