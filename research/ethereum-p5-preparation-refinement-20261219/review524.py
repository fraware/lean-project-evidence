"""Independent offline checks. Run inside the extracted p524-mir artifact."""
import collections
import hashlib
import json
from pathlib import Path
import subprocess
import sys
import tempfile


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def traces(path):
    result = set()
    for line in path.read_text().splitlines():
        fields = list(map(int, line.split()))
        require(fields and len(fields) % 6 == 0, path)
        result.add(tuple(tuple(fields[i:i+6]) for i in range(0, len(fields), 6)))
    return result


def decode(root):
    return subprocess.run([sys.executable, str(Path("decode524.py").resolve())],
                          cwd=root, capture_output=True, check=False)


with tempfile.TemporaryDirectory() as work:
    folder = Path(work) / "evidence"
    folder.mkdir()
    for mode in ("fast", "debug"):
        name = mode + ".mir"
        (folder / name).write_bytes(Path(name).read_bytes())
    original = decode(work)
    require(original.returncode == 0, original.stderr)
    require(original.stdout == Path("Program524.lean").read_bytes(), "decoder replay")
    for mode in ("fast", "debug"):
        file = folder / (mode + ".mir")
        data = file.read_bytes()
        require(b"Ordering::Release" in data, "release")
        file.write_bytes(data.replace(b"Ordering::Release", b"Ordering::Relaxed", 1))
        bad = decode(work)
        require(bad.returncode != 0 and b"MIR drift" in bad.stderr, "pin failed")
        file.write_bytes(data)
        paths = traces(Path(mode + ".cuts"))
        plain = traces(Path(mode + ".txt"))
        require({tuple(r for r in p if r[0] not in (20, 21)) for p in paths} == plain,
                "instrumentation mismatch")
        outcomes = collections.Counter()
        for path in paths:
            exits = [r[1] for r in path if r[0] == 21]
            require(len(exits) == 1, "exit count")
            outcomes[exits[0]] += 1
            effects = [r[0] for r in path if r[0] in (3, 4, 5, 7)]
            require(effects in {0: ([5], [4, 3, 5]), 1: ([3],), 2: ([7],)}[exits[0]],
                    "exit effects")
        require(set(outcomes) == {0, 1, 2}, "coverage")
        edges = json.loads(Path(mode + ".edges.json").read_text())
        print(mode, "paths", len(paths), "exits", sorted(outcomes.items()),
              "edges", len(edges), hashlib.sha256(data).hexdigest())
