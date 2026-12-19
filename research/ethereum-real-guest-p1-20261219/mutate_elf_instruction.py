#!/usr/bin/env python3
"""Flip one byte of the actual linked ELF's pinned leanvm_verify entry.

A structural checker that accepts the mutated binary must fail CI. Mutation is
on a temporary copy only and never executes the altered binary.
"""

import argparse
from pathlib import Path
import struct
import subprocess


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--original", required=True, type=Path)
    p.add_argument("--mutated", required=True, type=Path)
    args = p.parse_args()
    raw = bytearray(args.original.read_bytes())
    if raw[:4] != b"\x7fELF" or raw[4] != 2 or raw[5] != 1:
        raise ValueError("expected little-endian ELF64")
    symbols = subprocess.check_output(
        ["nm", "-an", str(args.original)], text=True,
    )
    candidates = []
    for line in symbols.splitlines():
        pieces = line.split()
        if len(pieces) == 3 and pieces[2] == "__leanvm_proved_vm_verify":
            candidates.append(int(pieces[0], 16))
    if len(candidates) != 1:
        raise ValueError(f"need exactly one pinned assembly symbol, found {candidates}")
    va = candidates[0]
    phoff, = struct.unpack_from("<Q", raw, 32)
    phentsize, phnum = struct.unpack_from("<HH", raw, 54)
    offsets = []
    for index in range(phnum):
        off = phoff + index * phentsize
        p_type, _, p_offset, p_vaddr, _, p_filesz, _, _ = struct.unpack_from("<IIQQQQQQ", raw, off)
        if p_type == 1 and p_vaddr <= va < p_vaddr + p_filesz:
            offsets.append(p_offset + va - p_vaddr)
    if len(offsets) != 1:
        raise ValueError(f"verifier instruction address not uniquely file-backed: {offsets}")
    offset = offsets[0]
    before = raw[offset]
    raw[offset] ^= 0x01
    args.mutated.write_bytes(raw)
    print(f"MUTATED pinned verifier instruction at ELF offset {offset}, VA {va:#x}: {before:#04x} -> {raw[offset]:#04x}")


if __name__ == "__main__":
    main()
