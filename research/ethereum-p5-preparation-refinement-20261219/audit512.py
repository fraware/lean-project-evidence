import json
from pathlib import Path

def check(rows, captures):
    if [r[0] for r in rows] != ["seal","enter","leave","enter","leave"]:
        raise ValueError("phase")
    generation, base, capacity = rows[0][1:]
    if generation <= 0 or base <= 0 or base % 4096 or capacity != 1150976:
        raise ValueError("layout")
    if any(row[1:] != rows[0][1:] for row in rows):
        raise ValueError("allocation changed")
    for record in captures:
        addr, length = record["context_words"][2:4]
        if addr != base or length > capacity or record["verdict"] != 1:
            raise ValueError("call mismatch")

lines = Path("trace.log").read_text().splitlines()
rows = [[s.split()[1], *map(lambda x: int(x,0),s.split()[2:])] for s in lines if s.startswith("TRACE512 ")]
captures = [json.loads(Path(f"entry.{i}.json").read_text()) for i in range(2)]
check(rows, captures)
for i in range(5):
    for col in (1,2,3):
        changed = [r.copy() for r in rows]
        changed[i][col] += 1
        try:
            check(changed, captures)
        except ValueError:
            continue
        raise RuntimeError("missed generation, address or extent change")
steps = [list(map(int,s.split()[1:])) for s in lines if s.startswith("STEP512 ")]
total, vacant, growth = map(sum,zip(*steps,strict=True))
if len(steps)!=1024 or total!=2419497 or vacant!=161100 or growth<=vacant:
    raise ValueError("unexpected operation totals")
if sum(s.startswith("PASS 512 read-only") for s in lines)!=2:
    raise ValueError("incomplete page checks")
if sum(s.startswith("PASS 512 rejected writable control") for s in lines)!=2:
    raise ValueError("writable control missing")
print("PASS 512 operations, vacant, occupied, capacity increases",total,vacant,total-vacant,growth)
print("PASS 512 two sealed calls, 15 rejected edits")
