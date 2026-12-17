#!/usr/bin/env python3
"""Read linked function bytes using the executable's PT_LOAD table and nm.
This is artifact discovery, not a proof of semantics for altered code."""
import hashlib
import json
import struct
import subprocess
import sys
from pathlib import Path

def read_symbol(path: Path, name: str) -> tuple[int, bytes]:
    data = path.read_bytes()
    if data[:6] != b"\x7fELF\x02\x01":
        raise ValueError("expected little-endian ELF64")
    if struct.unpack_from("<H", data, 18)[0] != 62:
        raise ValueError("expected x86-64 ELF")
    rows = [line.split() for line in subprocess.check_output(
        ["nm", "-S", "--defined-only", str(path)], text=True).splitlines()]
    hits = [r for r in rows if len(r) == 4 and r[3] == name and r[2] in ("T", "t")]
    if len(hits) != 1:
        raise ValueError(f"{name}: expected one text symbol, got {len(hits)}")
    addr, size = (int(v, 16) for v in hits[0][:2])
    if size <= 0:
        raise ValueError("empty symbol")
    phoff = struct.unpack_from("<Q", data, 32)[0]
    entsize, count = struct.unpack_from("<HH", data, 54)
    matches = []
    for i in range(count):
        kind, flags, offset, vaddr, _, filesz, _, _ = struct.unpack_from(
            "<IIQQQQQQ", data, phoff + entsize * i)
        if kind == 1 and flags & 1 and not flags & 2 and vaddr <= addr and addr + size <= vaddr + filesz:
            start = offset + addr - vaddr
            if start + size <= len(data):
                matches.append(data[start:start+size])
    if len(matches) != 1:
        raise ValueError("symbol lacks unique RX segment")
    return addr, matches[0]

def main() -> None:
    path, profile, manifest, dest = sys.argv[1:]
    path = Path(path)
    known = json.loads(Path(manifest).read_text())["profiles"]
    result = {"profile": profile, "file_sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "symbols": {}}
    for name in ("research_flag_cargo", "research_admission_cargo"):
        addr, raw = read_symbol(path, name)
        dis = subprocess.check_output(["objdump", "-d", "-w", "-M", "intel", "--disassemble="+name, str(path)], text=True)
        result["symbols"][name] = {
            "vaddr": addr, "length_bytes": len(raw), "sha256": hashlib.sha256(raw).hexdigest(),
            "matches_verified_baseline": raw.hex() == next(p["hex"] for p in known if p["cpu"] == "x86-64"),
            "matching_prior_profiles": [p["cpu"] for p in known if raw.hex() == p["hex"]],
            "disassembly": dis, "hex": raw.hex(),
        }
    Path(dest).write_text(json.dumps(result, indent=2)+"\n")
    for name, info in result["symbols"].items():
        print(profile, name, info["length_bytes"], info["sha256"], "matches", info["matching_prior_profiles"])

if __name__ == "__main__":
    main()
