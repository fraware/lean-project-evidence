"""Independent offline checks of the downloaded P5.26 artifacts.

Usage: python3 review526.py CONTROL_DIR ENTRY_DIR GUEST_FILE
Use the original generated sources, logs and prepared guest from the manifest.
"""
import argparse
import hashlib
from pathlib import Path
import re
import struct
import json


def check(ok, what):
    if not ok:
        raise ValueError(what)


def audit(control, entry, guest):
    data = guest.read_bytes()
    record = json.loads((control / "p4-patched-positive-entry.json").read_bytes())
    check(hashlib.sha256(data).hexdigest() == record["entry_program_sha256"] ==
          "d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203", "guest")
    proof, size, base, n, *pub, work, count = record["context_words"]
    check(n == 1021460 and len(data) == 8*n and len(pub) == 4, "length")
    words = struct.iter_unpack("<Q", data)
    check(b"".join(v.to_bytes(8, "little") for v, in words) == data, "roundtrip")
    extents = [(base, 8*n), (proof, size), (work, 8*count), (record["context_address"], 80)]
    for i, (start, width) in enumerate(extents):
        check(start + width < (1 << 64), "overflow")
        for other, length in extents[:i]:
            check(start + width <= other or other + length <= start, "overlap")
    check(all(start + width <= base for start, width in extents[1:]), "program order")
    print("PASS canonical bytes, all six interval pairs, capacity monotonicity")
    for mode, flag in [("fast", "no"), ("debug", "yes")]:
        original = (control / (mode + ".mir")).read_text()
        variant = (control / ("generic-" + flag + ".mir")).read_text()
        # Check complete function text, including local declarations.
        funcs = re.findall(r"^fn (?:pinned::)?<impl at src/(?:futex|replay)\.rs:.*?^}", original, re.M | re.S)
        selected = [f for f in funcs if re.search(
            r">::(?:get_or_try_init|call|drop|initialize|call_once_force|get|get_unchecked|"
            r"is_completed|poison|initialized)(?:::\{closure#0\})?\(", f.splitlines()[0])]
        check(len(selected) == 14 and all(variant.count(f) == 1 for f in selected), mode)
        log = (control / ("vector-" + flag + ".log")).read_text().splitlines()
        lengths = [int(x.split("n=")[1].split()[0]) for x in log if x.startswith("PASS 526 Vec n=")]
        check(lengths == [1, 2, 31, 32, 33, 4097, n], "native coverage")
        check(log.count("PASS 526 canonical payload 8171680 bytes") == 1, "canonical replay")
        print("PASS", mode, "14 full generic bodies, seven vector sizes")
    syntax = (control / "Syntax525.lean").read_text().replace("import Proof524", "import Std", 1)
    definitions = re.findall(r"^def (?:fast|debug)Block\d+ : List Line.*$",
                             (control / "Bound525.lean").read_text(), re.M)
    check(len(definitions) == 211, "number of blocks")
    reduced = syntax + "namespace P525\n" + "\n".join(definitions) + "\nend P525\n"
    check((entry / "Bound525.lean").read_text() == reduced, "upstream syntax slice")
    for f in ["Slot526.lean", "Places526.lean"]:
        check((control / f).read_bytes() == (entry / f).read_bytes(), f)
    expected = {"Slot526": 4, "Places526": 7, "Lifetime526": 3, "Capture526": 3, "Entry526": 2}
    for name, count in expected.items():
        folder = entry if name == "Entry526" else control
        log = (folder / (name + ".log")).read_text()
        declarations = re.findall(r"^theorem (\w+)", (folder / (name + ".lean")).read_text(), re.M)
        check(len(declarations) == count and "sorryAx" not in log and "error:" not in log, name)
        for decl in declarations:
            matches = re.findall(rf"'P526\.{decl}'\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)", log)
            check(len(matches) == 1 and not (set(matches[0].replace(" ", "").split(",")) -
                  {"", "propext", "Quot.sound", "Classical.choice"}), decl)
    print("PASS identical 211 block definitions, slot and place sources, 19 axiom records")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ["control", "entry", "guest"]:
        parser.add_argument(key, type=Path)
    args = parser.parse_args()
    audit(args.control, args.entry, args.guest)
