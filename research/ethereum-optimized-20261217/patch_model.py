#!/usr/bin/env python3
"""Apply a fail-closed, research-only POPCNT semantic/symbolic extension.
The caller verifies the exact upstream revisions before invoking this script.
No changes are pushed to either upstream repository.
"""
import json
import sys
from pathlib import Path

root = Path(sys.argv[1])
here = Path(__file__).parent
for scope, path, old, new in json.loads((here / "patches.json").read_text()):
    base = root / "formal/Proofs/elf"
    if scope == "kraken":
        base = base / ".lake/packages/Kraken"
    target = base / path
    source = target.read_text()
    if source.count(old) != 1:
        raise SystemExit(f"unexpected source occurrence count: {target}: {old!r}")
    target.write_text(source.replace(old, new))
    print("patched", scope, path)
