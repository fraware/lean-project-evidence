"""Verify the P5.34 evidence bundle from GitHub Actions. Python 3.11+."""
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
                    if m and "534" in m[1]:
                        ax = set(m[2].split(", ")) if m[2] else set()
                        require(ax <= {"propext", "Classical.choice", "Quot.sound"}, line)
                        require(facts.setdefault(m[1], ax) == ax, m[1])
            if gate["gate"] == "mir":
                require(digest(archive.read("Bound525.lean")) == manifest["decoded"], "MIR")
            if gate["gate"] in ("entry", "host"):
                lines = archive.read("replay.log").decode().splitlines()
                require(lines.count("PASS 534 EntryPre proof=189840 words=1021460 controls=3") == 2, lines)
                require(lines.count("PASS 533 Kraken data state pc=140737333455824 ranges=30 bytes=9228649") == 2, lines)
                if gate["gate"] == "host":
                    symbols = archive.read("symbols.txt").decode().splitlines()
                    for pc, fn in [(0x246bd0, "verify"), (0x246c80, "memcpy"), (0x246ce0, "memset")]:
                        require(f"{pc:016x} t __leanvm_proved_vm_{fn}" in symbols, fn)
                    require(any("unhinted rejection GOT slot 0x964420" in line and
                                "0x246c80" in line and "0x1dc6d0" in line for line in lines), lines)
                    require(lines.count("PASS 534 Host pc=140737333455824 functions=128 tables=22") == 2, lines)
    require(matched == {n for n in expected if n.endswith(".lean")}, sorted(matched))
    require(sorted(facts) == manifest["declarations"], sorted(facts))
    with inspect(folder, manifest["capture"]) as cap:
        require(digest(cap.read("observed529.so")) == manifest["elf"], "ELF")
        for i in range(2):
            data = cap.read(f"program.{i}.bin")
            entry = json.loads(cap.read(f"entry.{i}.json"))
            require(digest(data) == manifest["program"] == entry["entry_program_sha256"], i)
            require(entry["entry_pc"] == 140737333455824 and entry["verdict"] == 1, i)
            require(len(data) == 8 * entry["context_words"][3] == 8171680, i)
        require(manifest["program"] in cap.read("guest.log").decode(), "guest digest")
    print("PASS", len(manifest["runs"]), "gates,", len(matched), "Lean sources,",
          len(facts), "declarations and both captured entries")


if __name__ == "__main__":
    audit(Path(sys.argv[1]), json.loads(Path(__file__).with_name("P534.json").read_text()))
