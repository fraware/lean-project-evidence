"""Run after the positive build, keeping all imports at the validated versions."""
from pathlib import Path
import os
import subprocess
import re

def reject(module, name, old, new, diagnostic):
    text = Path(module + ".lean").read_text()
    if text.count(old) != 1:
        raise ValueError(f"{name} mutation anchor changed")
    path = Path(f"Bad{name}538.lean")
    path.write_text(text.replace(old, new))
    result = subprocess.run(
        ["lake", "env", "lean", "-DautoImplicit=false", "-DwarningAsError=true", str(path)],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=360, check=False)
    (Path(os.environ["GITHUB_WORKSPACE"]) / "evidence" / path.with_suffix(".log")).write_text(result.stdout)
    if (result.returncode != 1 or not re.search(diagnostic, result.stdout, re.I)
        or re.search("unknown module|unknown identifier|invalid import|heartbeat|timeout|stack overflow", result.stdout, re.I)):
        raise RuntimeError(f"{name} unexpected result {result.returncode}: {result.stdout[:600]}")
    print(f"PASS rejected {name}")

reject("Chain538", "Bus", "Assembly.verifyBusBalance538 hp", "Assembly.verifyBusBalance hp",
       r"missing dependency .*placed538.*verifyBusBalance538")
reject("Cuts538", "Limit", "row < np m → col < 2^row", "row < np m → col ≤ 2^row", "type mismatch")
reject("Release538", "Value", "(generate c n)) j).seen = 0", "(generate c n)) j).seen = 2", "type mismatch")
reject("Controls538", "Writer", "some (10,2,[0,42])", "some (10,1,[0,42])", "decide|false")
