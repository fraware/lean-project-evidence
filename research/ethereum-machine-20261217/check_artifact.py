#!/usr/bin/env python3
"""Check that the parsed Lean instruction text and assembled source are identical."""
import hashlib
import json
import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
binary = Path(sys.argv[2]).read_bytes()
manifest = json.loads((root / "docs/research/ethereum-flag-artifacts-20261217.json").read_text())
for profile in manifest["profiles"]:
    b = bytes.fromhex(profile["hex"])
    if len(b) != profile["length_bytes"] or hashlib.sha256(b).hexdigest() != profile["sha256"]:
        raise SystemExit(f"corrupt manifest: {profile['cpu']}")
base = next(p for p in manifest["profiles"] if p["cpu"] == "x86-64")
if binary != bytes.fromhex(base["hex"]):
    raise SystemExit("assembled bytes differ from the actual compiler artifact")
src = root / "research/ethereum-machine-20261217"
asm = [line.strip() for line in (src / "flag-baseline.s").read_text().splitlines()
       if line.startswith("  ")]
lean = re.findall(r"\.instr ⸨instr\| (.*?) ⸩", (src / "ResearchMachine.lean").read_text())
if asm != lean:
    raise SystemExit("Lean instruction sequence differs from the exact assembly source")
if asm.count("je .Ldone") != 1 or asm.count("ja .Ldone") != 1 or asm.count("jne .Ldone") != 1:
    raise SystemExit("wrong control-flow targets")
print(f"PASS: {len(binary)} bytes, {len(asm)} instructions, exact source and manifest identities")
