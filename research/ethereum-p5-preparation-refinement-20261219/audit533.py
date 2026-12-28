"""Offline integrity audit for downloaded run-ID.zip files. Python 3.11+."""
from pathlib import Path
import hashlib
import json
import re
import sys
import zipfile


def require(test, detail):
    if not test:
        raise ValueError(detail)


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def audit(folder, manifest):
    expected = {Path(p).name: v for p,v in manifest["blobs"].items()}
    facts = {}
    matched = set()
    for gate in manifest["runs"]:
        path = folder / f"{gate['id']}.zip"
        with path.open("rb") as f:
            require(hashlib.file_digest(f,"sha256").hexdigest() == gate["artifact"]["sha"], path)
        with zipfile.ZipFile(path) as archive:
            require(archive.testzip() is None, path)
            for name in archive.namelist():
                key = "probe533.rs" if name == "src/main.rs" else Path(name).name
                if key in expected:
                    require(blob(archive.read(name)) == expected[key], (path,key))
                    matched.add(key)
                if not name.endswith(".log"):
                    continue
                log = archive.read(name).decode()
                require("sorryAx" not in log, (path,name))
                for line in log.splitlines():
                    m = re.fullmatch(r"'([^']+)' depends on axioms: \[(.*)\]",line)
                    if m and ("533" in m[1] or m[1].endswith(".arbitraryCut")):
                        ax = set(m[2].split(", "))
                        require(ax <= {"propext","Classical.choice","Quot.sound"}, line)
                        require(facts.setdefault(m[1],ax) == ax, m[1])
            if gate["id"] == 52282193727:
                for model in ["stacked","tree"]:
                    for mode, reason in [("foreign","before the beginning"),("spare","uninitialized")]:
                        msg = archive.read(f"{model}-{mode}.log").decode()
                        require("Undefined Behavior" in msg and reason in msg, mode)
                    for seed in [1,11,37]:
                        require(b"PASS 533" in archive.read(f"{model}-{seed}.log"), (model,seed))
            if gate["id"] == 52282606287:
                lines = archive.read("replay.log").decode().splitlines()
                require(sum("ranges=30 bytes=9228649" in line for line in lines) == 2, lines)
            if gate["id"] == 52283076968:
                rows = archive.read("replay.log").decode().splitlines()
                counts = [int(x.split()[-1]) for x in rows if x.startswith("PASS 533")]
                require(counts == [3,24,19,17,1,21,17,16], counts)
    require(matched == {n for n in expected if n.endswith((".rs",".lean"))}, sorted(matched))
    require(len(facts) == manifest["declarations"], sorted(facts))
    print("PASS",len(manifest["runs"]),"archives,",len(matched),"sources,",len(facts),"declarations")


if __name__ == "__main__":
    audit(Path(sys.argv[1]), json.loads(Path(__file__).with_name("P533.json").read_text()))
