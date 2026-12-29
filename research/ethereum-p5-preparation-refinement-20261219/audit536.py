"""Audit downloaded P5.36 CI artifacts with Python 3.11+. No Lean execution here."""
import hashlib
import json
from pathlib import Path
import re
import sys
import zipfile


def require(test, message):
    if not test:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def blob(data):
    return hashlib.sha1(b"blob " + str(len(data)).encode() + b"\0" + data).hexdigest()


def audit(folder, gate):
    path = folder / f"{gate['run']}.zip"
    require(sha(path.read_bytes()) == gate["artifact"]["sha"], path)
    with zipfile.ZipFile(path) as z:
        names = z.namelist()
        require(len(names) == len(set(names)) and z.testzip() is None, path)
        for name, expected in gate["inputs"].items():
            require(blob(z.read(name)) == expected, name)
        for name, expected in gate["generated"].items():
            require(sha(z.read(name)) == expected, name)
        for name, expected in gate["proofs"].items():
            log = z.read(name + ".log").decode()
            require(not re.search(r"sorryAx|error:|warning:", log), name)
            entries = re.findall(r"'([^']+)' (?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)", log)
            require(sorted(key for key, _ in entries) == sorted(expected), (name, entries))
            for key, axioms in entries:
                require(set(re.findall(r"[\w.]+", axioms)) <=
                        {"propext", "Classical.choice", "Quot.sound"}, key)
        for name, fingerprint in gate.get("controls", {}).items():
            data = z.read(name + ".log")
            require(sha(data) == fingerprint and b"error:" in data, name)
            require(not re.search(rb"timeout|heartbeat|unknown identifier|unknown module|out of memory|stack overflow",
                                  data, re.I), name)
        print(f"PASS {path.name}  {sum(map(len,gate['proofs'].values()))} axiom reports"
              f"  {len(gate.get('controls', {}))} negative controls")


def main():
    report = json.loads(Path(__file__).with_name("P536.json").read_text())
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else Path.cwd()
    for gate in report["gates"]:
        audit(folder, gate)
    a, b = report["gates"]
    require(a["generated"] == b["generated"], "different generated proofs")
    for key in a["inputs"].keys() & b["inputs"].keys():
        require(a["inputs"][key] == b["inputs"][key], key)
    print("PASS identical common proof sources")


if __name__ == "__main__":
    main()
