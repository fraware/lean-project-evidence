#!/usr/bin/env python3
"""Bind the row-closure dispatch-prefix contract to exact linked x86-64 bytes.

The checker recognizes the complete opcode load, one-hot gate, BSF/TZCNT scan,
unsigned opcode bound, relocation-resolved table address and indirect jump for
the two pinned compiler profiles.  It also validates local reject-branch
targets and runs instruction-valid negative controls.

This is a structural decoder for one compiler block.  It is not a full x86-64
operational semantics or a proof of any handler body.
"""

from __future__ import annotations

from dataclasses import dataclass
import json
import struct
import subprocess
import sys
from pathlib import Path


@dataclass(frozen=True)
class Profile:
    load: int
    gate: int
    scan: int
    bound: int
    table: int
    reject: int
    gate_bytes: bytes
    gate_branch: int
    gate_condition: bytes
    targets: tuple[int, ...]


PROFILES = {
    "x86-64": Profile(
        load=0x85,
        gate=0x89,
        scan=0x9C,
        bound=0xA1,
        table=0xAB,
        reject=0x39B,
        # lea r9,[rdi-1]; mov r10,rdi; xor r10,r9; cmp r10,r9
        gate_bytes=bytes.fromhex("4c8d4fff4989fa4d31ca4d39ca"),
        gate_branch=0x96,
        gate_condition=bytes.fromhex("0f86"),  # jbe reject
        targets=(0xBB, 0xBB, 0x1AC, 0x36B, 0xBB, 0x290),
    ),
    "haswell": Profile(
        load=0x85,
        gate=0x89,
        scan=0x98,
        bound=0x9D,
        table=0xA7,
        reject=0x342,
        # popcnt r9,rdi; cmp r9d,1
        gate_bytes=bytes.fromhex("f34c0fb8cf4183f901"),
        gate_branch=0x92,
        gate_condition=bytes.fromhex("0f85"),  # jne reject
        targets=(0xB7, 0xB7, 0x1A8, 0x312, 0xB7, 0x28C),
    ),
}


def load_segments(binary: bytes) -> list[tuple[int, int, int, int, int, int, int, int]]:
    if len(binary) < 64 or binary[:6] != b"\x7fELF\x02\x01":
        raise ValueError("not a little-endian ELF64 binary")
    phoff = struct.unpack_from("<Q", binary, 32)[0]
    entsize, count = struct.unpack_from("<HH", binary, 54)
    if entsize < 56 or phoff + entsize * count > len(binary):
        raise ValueError("invalid ELF program-header bounds")
    return [
        struct.unpack_from("<IIQQQQQQ", binary, phoff + i * entsize)
        for i in range(count)
    ]


def file_offset(segments: list[tuple[int, ...]], addr: int, size: int) -> int:
    matches = [
        segment[2] + addr - segment[3]
        for segment in segments
        if segment[0] == 1
        and segment[3] <= addr
        and addr + size <= segment[3] + segment[5]
    ]
    if len(matches) != 1:
        raise ValueError(f"unmapped or ambiguous virtual range {addr:#x}..{addr + size:#x}")
    return matches[0]


def branch_target(body: bytes, instruction: int, condition: bytes) -> int:
    if body[instruction : instruction + 2] != condition:
        raise ValueError(
            f"conditional branch drift at +{instruction:#x}: "
            f"{body[instruction:instruction + 2].hex()}"
        )
    displacement = struct.unpack_from("<i", body, instruction + 2)[0]
    return instruction + 6 + displacement


def expect(body: bytes, offset: int, expected: bytes, label: str) -> None:
    actual = body[offset : offset + len(expected)]
    if actual != expected:
        raise ValueError(
            f"{label} drift at +{offset:#x}: "
            f"observed={actual.hex()}, expected={expected.hex()}"
        )


def check_body(body: bytes, profile_name: str) -> None:
    try:
        profile = PROFILES[profile_name]
    except KeyError as exc:
        raise ValueError(f"unsupported CPU profile {profile_name!r}") from exc

    if len(body) <= profile.reject:
        raise ValueError("row closure shorter than the pinned rejection target")

    # Slot 3 of the column-major row is loaded into RDI.
    expect(body, profile.load, bytes.fromhex("488b3cfa"), "opcode load")
    expect(body, profile.gate, profile.gate_bytes, "one-hot gate")
    if branch_target(body, profile.gate_branch, profile.gate_condition) != profile.reject:
        raise ValueError("one-hot rejection branch target drift")

    # F3 48 0F BC /r is TZCNT with BMI1 and REP-BSF otherwise.  The accepted
    # input is nonzero and the following CMP overwrites the flags used by JA.
    expect(body, profile.scan, bytes.fromhex("f3480fbcff"), "BSF/TZCNT scan")
    expect(body, profile.bound, bytes.fromhex("4883ff05"), "opcode <= 5 compare")
    if branch_target(body, profile.bound + 4, bytes.fromhex("0f87")) != profile.reject:
        raise ValueError("opcode-bound rejection branch target drift")

    # LEA r9,[rip+disp32]; MOVSXD rdi,[r9+rdi*4]; ADD rdi,r9; JMP rdi.
    expect(body, profile.table, bytes.fromhex("4c8d0d"), "jump-table LEA")
    expect(
        body,
        profile.table + 7,
        bytes.fromhex("49633cb94c01cfffe7"),
        "indexed indirect jump",
    )


def linked_closure(binary_path: Path, graph_path: Path) -> tuple[bytes, int, bytes, int]:
    raw = binary_path.read_bytes()
    graph = json.loads(graph_path.read_text())
    symbol = next(
        (
            name
            for name in graph["sections"]
            if name.startswith("_RNCNv")
            and "38is_valid_encoding_of_a_leanisa_program0" in name
        ),
        None,
    )
    if symbol is None:
        raise ValueError("admission row closure absent from exact object graph")
    info = graph["sections"][symbol]
    rows = [
        line.split()
        for line in subprocess.check_output(
            ["nm", "-S", "--defined-only", str(binary_path)], text=True
        ).splitlines()
    ]
    hits = [
        row
        for row in rows
        if len(row) == 4 and row[3] == symbol and row[2] in {"t", "T"}
    ]
    if len(hits) != 1:
        raise ValueError(f"ambiguous linked row closure: {hits}")
    address, length = (int(value, 16) for value in hits[0][:2])
    if length != info["length_bytes"]:
        raise ValueError("linked closure size drift")
    segments = load_segments(raw)
    offset = file_offset(segments, address, length)
    return raw[offset : offset + length], address, raw, segments


def check(binary_path: Path, graph_path: Path, profile_name: str) -> None:
    body, address, raw, segments = linked_closure(binary_path, graph_path)
    profile = PROFILES[profile_name]
    check_body(body, profile_name)

    # Resolve the table in the linked image and bind all six entries to the
    # same offsets copied into the Lean theorem.
    displacement = struct.unpack_from("<i", body, profile.table + 3)[0]
    table_address = address + profile.table + 7 + displacement
    observed = []
    for opcode in range(6):
        entry_address = table_address + 4 * opcode
        entry_offset = file_offset(segments, entry_address, 4)
        relative = struct.unpack_from("<i", raw, entry_offset)[0]
        observed.append(table_address + relative - address)
    if tuple(observed) != profile.targets:
        raise ValueError(
            f"dispatch target map drift: observed={observed}, expected={profile.targets}"
        )

    # Negative controls retain valid instruction encodings and branch targets.
    # Each must still fail because it changes the bound or accepted condition.
    poisoned_bound = bytearray(body)
    poisoned_bound[profile.bound + 3] = 6
    try:
        check_body(poisoned_bound, profile_name)
    except ValueError as exc:
        if "opcode <= 5 compare drift" not in str(exc):
            raise
    else:
        raise ValueError("opcode-bound mutation escaped the dispatch checker")

    poisoned_gate = bytearray(body)
    # Swap JBE↔JA for baseline and JNE↔JE for Haswell: each result is still a
    # valid near conditional branch to the same in-bounds rejection block.
    poisoned_gate[profile.gate_branch + 1] ^= 0x01
    try:
        check_body(poisoned_gate, profile_name)
    except ValueError as exc:
        if "conditional branch drift" not in str(exc):
            raise
    else:
        raise ValueError("one-hot condition mutation escaped the dispatch checker")

    print(f"PASS: {profile_name} exact opcode load and one-hot gate")
    print(f"PASS: {profile_name} nonzero BSF/TZCNT scan followed by flag-overwriting CMP")
    print(f"PASS: {profile_name} unsigned opcode bound and rejection target")
    print(f"PASS: {profile_name} relocation-resolved six-entry target map {observed}")
    print(f"PASS: {profile_name} instruction-valid negative controls rejected")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: check_dispatch_prefix.py LINKED_ELF GRAPH_JSON CPU")
    check(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
