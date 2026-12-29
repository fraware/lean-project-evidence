"""Verify the frozen P5.37 archives offline with Python 3.11 or later."""
from pathlib import Path
import hashlib
import json
import re
import sys
import zipfile


def require(ok, detail):
    if not ok:
        raise ValueError(detail)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def verify(folder, gate):
    path = folder / f"{gate['run']}.zip"
    require(digest(path.read_bytes()) == gate["artifact"]["sha"], path)
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(z.testzip() is None and len(names) == len(set(names)), path)
        for name, sha in gate["files"].items():
            require(digest(z.read(name)) == sha, name)
        reports = []
        for name in names:
            if not name.endswith(".log") or name.startswith("Bad"):
                continue
            log = z.read(name).decode()
            require(not re.search(r"sorryAx|error:|warning:", log), name)
            if not name.endswith("537.log"):
                continue
            for key, axioms in re.findall(r"'([^']+)' depends on axioms:\s*\[([^\]]*)\]",log):
                require(set(re.findall(r"[\w.]+", axioms)) <=
                        {"propext", "Classical.choice", "Quot.sound"}, key)
                reports.append(key)
        require(sorted(reports) == gate["reports"], reports)
        print(f"PASS {path.name} with {len(reports)} P5.37 axiom reports")
        if gate["phase"] == "combined":
            require(len(set(reports)) == 19, reports)
            for name in ["Exit","Flag","Multiply","Count","Slot","Observation"]:
                log = z.read(f"Bad{name}537.log").decode()
                require("error:" in log and not re.search(
                    "heartbeat|unknown identifier|unknown module|timeout|unexpected token",log,re.I), name)
                if name == "Count":
                    require("omega could not prove the goal" in log, name)
            replay = z.read("replay.log").decode()
            for idx in (0,1):
                require(replay.count(f"PASS 537 snapshot={idx} stack=18768 constants=22 slots=2 controls=5") == 1, idx)
            require(replay.count("PASS 534 EntryPre") == 2, "EntryPre")
            require(replay.count("PASS 533 Kraken data state") == 2, "ranges")
            print("PASS six proof controls and both reconstructed entries")


def main():
    report = json.loads(Path(__file__).with_name("P537.json").read_text())
    folder = Path(sys.argv[1]) if len(sys.argv)>1 else Path.cwd()
    require(digest((folder / "recheck537.log").read_bytes()) == report["localWitnessSHA256"], "witness")
    for gate in report["gates"]:
        verify(folder,gate)
    a,b = report["gates"]
    for name in ("Outer536.lean","Expanded536.lean","Generated536.lean","Closed536.lean"):
        require(a["files"][name] == b["files"][name], name)
    print("PASS common P5.36 proof sources")


if __name__ == "__main__":
    main()
