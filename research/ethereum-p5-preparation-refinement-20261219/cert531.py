"""Compile the seven allocator projections into decidable Lean certificates."""
from pathlib import Path
import re
import sys

print("import Lease531\nopen Lease531")
for i, name in enumerate(["release", *(f"{m}-{s}" for m in ("tree", "stacked") for s in (1, 11, 37))]):
    lines = (Path(sys.argv[1]) / f"{name}.log").read_text().splitlines()
    rows = []
    for line in lines:
        if line.startswith("EVENT "):
            if not re.fullmatch(r"EVENT [0-9]+ [0-9]+ [0-9]+ [0-5]", line):
                raise ValueError(line)
            ticket, base, size, op = map(int, line.split()[1:])
            rows.append(f"(⟨{ticket},{base},{size}⟩,{op})")
    if len(rows) != 6 or sum(line.startswith("PASS 531 ticket ") for line in lines) != 1:
        raise ValueError(f"{name}: incomplete projection")
    print(f"-- {name}")
    print(f"theorem trace{i} : run .absent [{','.join(rows)}] = some .freed := by decide +kernel")
    print(f"#print axioms trace{i}")
