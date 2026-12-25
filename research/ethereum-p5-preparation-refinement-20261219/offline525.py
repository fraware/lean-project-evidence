"""Run in the unzipped p525-translation artifact root using Python 3.12."""
import contextlib
import hashlib
import io
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

from review525 import audit, require


def rejected(mode, candidate, expected):
    try:
        with contextlib.redirect_stdout(io.StringIO()):
            audit(mode, candidate, forms)
    except ValueError as exc:
        require(str(exc) == expected, f"wrong rejection: {exc}, expected {expected}")
        return
    raise ValueError(f"surviving variant at {expected}")


with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    (root / "evidence").mkdir()
    for name in ("fast.mir", "debug.mir"):
        shutil.copyfile(name, root / "evidence" / name)
    shutil.copyfile("forms525.txt", root / "forms525.txt")
    subprocess.run([sys.executable, Path("generate525.py").resolve()], cwd=root, check=True)
    for name in ("Syntax525.lean", "Bound525.lean"):
        data = Path(name).read_bytes()
        require((root / name).read_bytes() == data, name)
        print(name, hashlib.sha256(data).hexdigest())

bound = Path("Bound525.lean").read_text()
forms = dict(line.split(" ", 1) for line in Path("forms525.txt").read_text().splitlines())
for mode in ("fast", "debug"):
    audit(mode, bound, forms)
    mutations = 0
    for hit in re.finditer(rf"^theorem ({mode}Block\d+)Bytes : Certified \w+ \d+ (true|false) \1 \[(.*)\] := ", bound, re.M):
        key, flag, packed = hit.groups()
        rejected(mode, bound[:hit.start(2)] + ("true" if flag == "false" else "false")
                 + bound[hit.end(2):], key)
        mutations += 1
        # Flip the low bit of each packed line, including header and closing brace.
        for value in re.finditer(r"\d+", packed):
            pos = hit.start(3)
            rejected(mode, bound[:pos + value.start()] + str(int(value[0]) ^ 1)
                     + bound[pos + value.end():], key)
            mutations += 1
    require(mutations == {"fast": 510, "debug": 568}[mode], "mutation count")
    print(mode, mutations, "external binding mutations rejected")
