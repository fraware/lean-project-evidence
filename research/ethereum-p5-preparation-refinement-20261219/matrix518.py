"""Require the complete 3 x 6 diagnostic matrix, including false claims."""
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_text().splitlines()
observed = {}
for row in lines:
    tag, backend, name, result = row.split()
    if tag != "MATRIX" or (backend, name) in observed:
        raise ValueError(row)
    observed[backend, name] = result
expected = {}
for backend in ("bundled", "original", "corrected"):
    for name in ("direct517","shift517","transfer517","single517","stale518","short518"):
        ok = name == "single517" or (name.endswith("517") and backend=="corrected")
        if name == "stale518":
            ok = backend != "corrected"
        expected[backend,name] = "verified" if ok else "counterexample"
if observed != expected:
    raise ValueError(set(expected.items()) ^ set(observed.items()))
print("PASS 518 matched all 18 predicted outcomes")
