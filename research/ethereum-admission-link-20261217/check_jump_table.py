#!/usr/bin/env python3
"""Check the exact linked x86-64 opcode jump table in the original admission closure.

All addresses are resolved from the linked ELF, not guessed from objdump's
zero-filled pre-relocation object. This checks table placement and instruction
boundaries, not the meaning of the target handlers or native correctness.
"""
from __future__ import annotations

import json
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path


def load_segments(binary: bytes) -> list[tuple[int, int, int, int, int, int, int, int]]:
    if len(binary) < 64 or binary[:6] != b"\x7fELF\x02\x01":
        raise ValueError("not a little-endian ELF64 binary")
    phoff = struct.unpack_from("<Q", binary, 32)[0]
    entsize, count = struct.unpack_from("<HH", binary, 54)
    if entsize < 56 or phoff + entsize * count > len(binary):
        raise ValueError("invalid ELF program-header bounds")
    return [struct.unpack_from("<IIQQQQQQ", binary, phoff + i * entsize)
            for i in range(count)]


def file_offset(segments: list[tuple[int, ...]], addr: int, size: int) -> int:
    if size < 0:
        raise ValueError("negative size")
    candidates = [
        seg[2] + addr - seg[3]
        for seg in segments
        if seg[0] == 1 and seg[3] <= addr and addr + size <= seg[3] + seg[5]
    ]
    if len(candidates) != 1:
        raise ValueError(f"unmapped or ambiguous virtual range {addr:#x}..{addr+size:#x}")
    return candidates[0]


def check(binary_path: Path, graph_path: Path, cpu: str, *, negative: bool = False) -> None:
    raw = binary_path.read_bytes()
    graph = json.loads(graph_path.read_text())
    segments = load_segments(raw)
    symbol = next(
        (name for name in graph["sections"]
         if name.startswith("_RNCNv") and
         "38is_valid_encoding_of_a_leanisa_program0" in name),
        None,
    )
    if symbol is None:
        raise ValueError("admission row closure absent from exact object graph")
    info = graph["sections"][symbol]
    nm = subprocess.check_output(
        ["nm", "-S", "--defined-only", str(binary_path)], text=True
    )
    entries = [line.split() for line in nm.splitlines()]
    matching = [parts for parts in entries
                if len(parts) == 4 and parts[3] == symbol
                and parts[2] in {"t", "T"}]
    if len(matching) != 1:
        raise ValueError(f"ambiguous linked row closure: {matching}")
    addr, length = (int(s, 16) for s in matching[0][:2])
    if length != info["length_bytes"]:
        raise ValueError("linked closure size drift")
    body = raw[file_offset(segments, addr, length):
               file_offset(segments, addr, length) + length]
    original = bytes.fromhex(info["hex"])
    if len(body) != len(original):
        raise ValueError("object length drift")

    # The observed LLVM pattern is LEA r9,[rip+disp32], MOVSXD rdi,[r9+rdi*4],
    # ADD rdi,r9, JMP rdi. The 4-byte RIP displacement is a relocation.
    suffix = bytes.fromhex("49633cb94c01cfffe7")
    offsets = [
        i for i in range(length - (7 + len(suffix)) + 1)
        if original[i:i+7] == bytes.fromhex("4c8d0d00000000")
        and original[i+7:i+7+len(suffix)] == suffix
    ]
    if len(offsets) != 1:
        raise ValueError(f"expected exactly one opcode jump table idiom, got {offsets}")
    i = offsets[0]
    rodata_relocations = [
        edge for edge in info["relocations"]
        if edge["offset"] == i + 3 and edge["kind"] == "R_X86_64_PC32"
        and edge["target"].startswith(".rodata.")
    ]
    if len(rodata_relocations) != 1:
        raise ValueError("missing exact jump-table data relocation")
    disp = struct.unpack_from("<i", body, i+3)[0]
    table_addr = addr + i + 7 + disp

    # Compare against every *real* instruction boundary in the original body.
    boundaries = set()
    for line in info["disassembly"].splitlines():
        match = re.match(r"^\s*([0-9a-f]+):\s+", line)
        if match:
            boundaries.add(int(match.group(1), 16))
    if not boundaries or max(boundaries) >= length:
        raise ValueError("missing or malformed disassembly boundaries")

    offsets_by_opcode = []
    for opcode in range(6):
        entry_addr = table_addr + 4*opcode
        off = file_offset(segments, entry_addr, 4)
        rel = struct.unpack_from("<i", raw, off)[0]
        target = table_addr + rel
        target_offset = target - addr
        if target_offset not in boundaries:
            raise ValueError(
                f"opcode {opcode} jumps outside instruction boundaries: "
                f"entry={entry_addr:#x}, target={target:#x}, offset={target_offset:#x}"
            )
        offsets_by_opcode.append(target_offset)
        print(f"PASS: linked opcode {opcode} entry {entry_addr:#x}"
              f" → row-closure instruction +{target_offset:#x}")

    if len(set(offsets_by_opcode)) < 4:
        raise ValueError("unexpected opcode target aliasing")
    expected = {
        "x86-64": [0xbb, 0xbb, 0x1ac, 0x36b, 0xbb, 0x290],
        "haswell": [0xb7, 0xb7, 0x1a8, 0x312, 0xb7, 0x28c],
    }
    if cpu not in expected:
        raise ValueError(f"unrecognized CPU profile {cpu!r}")
    if offsets_by_opcode != expected[cpu]:
        raise ValueError(f"jump-table mapping drift {cpu}: "
                         f"observed={offsets_by_opcode}, expected={expected[cpu]}")
    if negative:
        return

    # A hostile relocation that still lands on a valid instruction must fail.
    # This proves that a boundary check alone is not being mistaken for a
    # binding of the six opcode numbers to their handlers.
    poisoned = bytearray(raw)
    deref_entry = file_offset(segments, table_addr + 4*3, 4)
    to_xor_handler = addr + expected[cpu][0] - table_addr
    struct.pack_into("<i", poisoned, deref_entry, to_xor_handler)
    with tempfile.TemporaryDirectory() as temp_dir:
        poisoned_path = Path(temp_dir) / "poisoned-probe"
        poisoned_path.write_bytes(poisoned)
        try:
            check(poisoned_path, graph_path, cpu, negative=True)
        except ValueError as exc:
            if "jump-table mapping drift" not in str(exc):
                raise
        else:
            raise ValueError("corrupted opcode dispatch escaped the checker")
    print("PASS: mutated in-bounds DEREF-to-XOR dispatch was rejected")
    print("PASS: six opcode targets match the pinned original compiler layout")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: check_jump_table.py LINKED_ELF GRAPH_JSON CPU")
    check(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
