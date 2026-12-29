"""Single-edit proof sensitivity tests. Run in the directory containing the passing modules."""
from pathlib import Path
import re
import subprocess
import sys

out = Path(sys.argv[1])
cases = [
    ("Exit", "Execution", "v.pc = Host.addrOf (k+b24Offset)", "v.pc = Host.addrOf (k+b25Offset)"),
    ("Flag", "Execution", "ok = true ∧ v.pc", "ok = false ∧ v.pc"),
    ("Multiply", "Loop", "v.pc = Host.addrOf (k + b10Offset) ∧ B m0", "v.pc = Host.addrOf (k + b11Offset) ∧ B m0"),
    ("Count", "Loop", "v) (2^i) 0) s", "v) (2^i+1) 0) s"),
    ("Slot", "Platform", 'apart (gotAddr "memcpy") 8 (gotAddr "memset") 8',
     'apart (gotAddr "memcpy") 8 (gotAddr "memset") 7'),
    ("Observation", "Caller", ").seen = 0)", ").seen = 2)"),
]
for name, module, old, new in cases:
    src = Path(f"{module}537.lean").read_text()
    if src.count(old) != 1:
        raise ValueError(f"{name} anchor changed")
    path = Path(f"Bad{name}537.lean")
    path.write_text(src.replace(old,new))
    result = subprocess.run(["lake","env","lean","-DautoImplicit=false","-DwarningAsError=true",str(path)],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=360)
    log = result.stdout
    (out / (path.stem + ".log")).write_text(log)
    if (result.returncode != 1 or not re.search(r"(?m)^"+re.escape(str(path))+r":\d+:\d+: error:",log)
            or not re.search(("omega could not prove the goal" if name == "Count" else "mismatch|unsolved goals|failed to unify|tactic .* failed|not definitionally equal"),log,re.I)
            or re.search("heartbeat|timeout|unknown identifier|unknown module|out of memory|stack overflow|unexpected token",log,re.I)):
        raise RuntimeError(f"unconfirmed rejection for {name}: {log[:700]}")
    print(f"PASS rejected {name}",flush=True)
