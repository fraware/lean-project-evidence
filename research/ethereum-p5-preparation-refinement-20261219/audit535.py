"""Verify the P5.35 evidence bundle from GitHub Actions. Python 3.11+."""
from pathlib import Path
import hashlib
import json
import re
import sys
import zipfile


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def inspect(folder, gate):
    path = folder / f"{gate['id']}.zip"
    with path.open("rb") as f:
        require(hashlib.file_digest(f, "sha256").hexdigest() == gate["artifact"]["sha"], path)
    archive = zipfile.ZipFile(path)
    require(archive.testzip() is None, path)
    require(len(archive.namelist()) == len(set(archive.namelist())), path)
    return archive


def audit(folder, manifest):
    expected = {Path(p).name: v for p, v in manifest["blobs"].items()}
    facts = {}
    matched = set()
    for gate in manifest["runs"]:
        with inspect(folder, gate) as archive:
            for name in archive.namelist():
                if name in expected:
                    require(blob(archive.read(name)) == expected[name], name)
                    matched.add(name)
                if not name.endswith(".log"):
                    continue
                log = archive.read(name).decode()
                require("sorryAx" not in log and "error:" not in log, name)
                for line in log.splitlines():
                    m = re.fullmatch(r"'([^']+)' depends on axioms: \[(.*)\]", line)
                    if m and "535" in m[1]:
                        ax = set(m[2].split(", ")) if m[2] else set()
                        require(ax <= {"propext", "Classical.choice", "Quot.sound"}, line)
                        require(facts.setdefault(m[1], ax) == ax, m[1])
            if gate["gate"] == "engine":
                require(digest(archive.read("Bound525.lean")) == manifest["decoded"], "decoded input")
            if gate["gate"] in ("witness", "jemalloc"):
                require(b"release: 1.100.1" in archive.read("compiler.log"), "compiler")
                require(archive.read("rust.log").decode().splitlines() ==
                        ["PASS 535 three lifetimes, 12 callbacks, 120 rejected records"], "callback totals")
                lines = archive.read("replay.log").decode().splitlines()
                reasons = ["occurrence","context","context","publication","load","call relocation","program","generation"]
                require(lines == [f"rejected {i} {r}" for i,r in enumerate(reasons)] +
                        [f"PASS 535 50 windows 8 controls {manifest['program']}"], lines)
                with inspect(folder, manifest["capture"]) as cap:
                    for name in ("audit512.rs", "bridge514.rs"):
                        require(archive.read(name) == cap.read(name), name)
                if gate["gate"] == "jemalloc":
                    require(b'allocator feature "library"' in archive.read("features.txt"), "backend")
                    system = archive.read("borrow535.rs")
                    target = system.replace(b"std::alloc::System", b"allocator::Jemalloc").replace(b"System", b"Jemalloc")
                    require(archive.read("main.rs") == target, "harness drift")
    require(matched == {n for n in expected if not n.endswith(".yml")}, sorted(matched))
    require(sorted(facts) == manifest["declarations"], sorted(facts))
    print("PASS",len(manifest["runs"]),"gates,",len(matched),"sources,",len(facts),"declarations")


if __name__ == "__main__":
    audit(Path(sys.argv[1]), json.loads(Path(__file__).with_name("P535.json").read_text()))
