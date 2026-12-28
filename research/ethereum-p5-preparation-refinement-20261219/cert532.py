"""Generate independent kernel reductions from selected allocation events."""
from pathlib import Path
import sys


def parse(path):
    events = []
    keys = {}
    open_calls = set()
    peak = 0
    for line in path.read_text().splitlines():
        if not line.startswith("EVENT "):
            continue
        idx, raw, base, n, op = map(int, line.split()[1:])
        if op == 0:
            if idx != len(keys) or raw <= max([0] + [v[0] for v in keys.values()]):
                raise ValueError("generation order")
            keys[idx] = (raw,base,n)
            events.append(f".alloc {base} {n}")
        elif keys[idx] != (raw,base,n):
            raise ValueError("layout drift")
        elif op == 5:
            events.append(f".free {idx} {base} {n}")
        elif 10 <= op <= 14:
            events.append(f".borrow {idx} {base} {n} {op-10}")
            open_calls.add((idx,op-10))
            peak = max(peak,len(open_calls))
        elif 20 <= op <= 24:
            events.append(f".finish {idx} {op-20}")
            open_calls.remove((idx,op-20))
        else:
            raise ValueError(line)
    if len(keys) != 3 or len(events) != 16 or peak != 4 or open_calls or sum(
            e.startswith(".free") for e in events) != 3:
        raise ValueError("incomplete projection")
    return ",\n  ".join(events)


print("import Borrow532\nopen Borrow532\nset_option maxRecDepth 8192")
print("set_option maxHeartbeats 4000000")
for i, arg in enumerate(sys.argv[1:]):
    path = Path(arg)
    print(f"-- {path.name}\ndef trial{i} : List Event := [{parse(path)}]")
    print(f"theorem accepted{i} : (exec empty trial{i}).isSome = true := by decide +kernel")
    print(f"#print axioms accepted{i}")
