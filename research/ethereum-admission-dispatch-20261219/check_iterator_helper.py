#!/usr/bin/env python3
"""Recognize the exact 115-byte `zero_from` Range::all helper.

The helper is identical in the x86-64 and Haswell objects.  This checker binds
its range initialization, slot-major index recurrence, bounds-panic edge,
zero comparison, early exit, cursor update and Boolean return convention to
the pinned object and linked image.  Arithmetic safety and the recursive scan
contract are proved in `ResearchDispatch.lean`.
"""

from __future__ import annotations

import hashlib
import json
import struct
import subprocess
import sys
from pathlib import Path

from check_dispatch_prefix import expect, file_offset, load_segments


HELPER_SHA256 = "6d04c07c1aedc872798ce6b0976954e590e52e3bc76176211d57476a497a7d67"


def short_target(body: bytes, instruction: int, opcode: bytes) -> int:
    expect(body, instruction, opcode, "short conditional branch")
    displacement = struct.unpack_from("<b", body, instruction + 1)[0]
    return instruction + 2 + displacement


def check_body(body: bytes) -> None:
    if len(body) != 115:
        raise ValueError(f"iterator-helper length drift: {len(body)}")

    # Range state and empty-range path. CMOVA selects the exclusive end when
    # end > start; JBE handles end <= start.
    expect(
        body,
        0x00,
        bytes.fromhex("50488b17488b4f084839d14989d04c0f47c1"),
        "range initialization",
    )
    if short_target(body, 0x12, bytes.fromhex("76")) != 0x59:
        raise ValueError("empty-range branch target drift")

    # Closure environment: n pointer, pc pointer, words pointer and length.
    expect(
        body,
        0x14,
        bytes.fromhex("488b46104c8b5e184c8b0e488b76084c8b10"),
        "captured slice/n/pc loads",
    )
    # Initial slot-major index: n * start + pc.
    expect(body, 0x26, bytes.fromhex("4c89d0480fafc2490303"), "initial index")

    expect(body, 0x30, bytes.fromhex("4839f0"), "slice bounds compare")
    if short_target(body, 0x33, bytes.fromhex("73")) != 0x5D:
        raise ValueError("bounds-panic branch target drift")
    expect(body, 0x35, bytes.fromhex("4c8d5a01"), "cursor successor")
    expect(body, 0x39, bytes.fromhex("49833cc100"), "zero-word compare")
    if short_target(body, 0x3E, bytes.fromhex("75")) != 0x4E:
        raise ValueError("nonzero early-exit target drift")
    expect(body, 0x40, bytes.fromhex("4c01d04c89da4d39d8"), "index/cursor step")
    if short_target(body, 0x49, bytes.fromhex("75")) != 0x30:
        raise ValueError("iterator back-edge target drift")

    # Cursor update and break indicator: AL is one exactly when the scan
    # stopped before the exclusive end.
    expect(
        body,
        0x4B,
        bytes.fromhex("4c89da4c891f4839ca0f92c059c3"),
        "cursor update and return",
    )
    expect(body, 0x59, bytes.fromhex("31c059c3"), "empty-range return")

    # Panic path increments and stores the range cursor before calling the
    # pinned Rust bounds-check routine through a relocation.
    expect(body, 0x5D, bytes.fromhex("48ffc2488917488d15"), "bounds-panic prelude")
    expect(body, 0x6A, bytes.fromhex("4889c7ff15"), "bounds-panic call")


def linked_helper(binary_path: Path, graph_path: Path) -> tuple[bytes, dict[str, object]]:
    raw = binary_path.read_bytes()
    graph = json.loads(graph_path.read_text())
    matches = [
        (name, info)
        for name, info in graph["sections"].items()
        if info["length_bytes"] == 115 and "try_foldu" in name
    ]
    if len(matches) != 1:
        raise ValueError(f"ambiguous iterator helper inventory: {len(matches)}")
    symbol, info = matches[0]
    original = bytes.fromhex(info["hex"])
    if hashlib.sha256(original).hexdigest() != HELPER_SHA256:
        raise ValueError("iterator-helper object hash drift")
    relocations = [(edge["offset"], edge["kind"]) for edge in info["relocations"]]
    if relocations != [(102, "R_X86_64_PC32"), (111, "R_X86_64_GOTPCREL")]:
        raise ValueError(f"iterator-helper relocation drift: {relocations}")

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
        raise ValueError(f"missing linked iterator helper: {hits}")
    address, length = (int(value, 16) for value in hits[0][:2])
    if length != 115:
        raise ValueError("linked iterator-helper size drift")
    segments = load_segments(raw)
    offset = file_offset(segments, address, length)
    return raw[offset : offset + length], info


def check(binary_path: Path, graph_path: Path, profile: str) -> None:
    if profile not in {"x86-64", "haswell"}:
        raise ValueError(f"unsupported CPU profile {profile!r}")
    body, _ = linked_helper(binary_path, graph_path)
    check_body(body)

    # Valid encodings with altered semantics must fail closed.
    poisoned_zero = bytearray(body)
    poisoned_zero[0x3D] = 1  # CMP [r9+rax*8],1
    try:
        check_body(poisoned_zero)
    except ValueError as exc:
        if "zero-word compare drift" not in str(exc):
            raise
    else:
        raise ValueError("zero-comparison mutation escaped the helper checker")

    poisoned_return = bytearray(body)
    poisoned_return[0x55] = 0x93  # SETAE AL instead of SETB AL
    try:
        check_body(poisoned_return)
    except ValueError as exc:
        if "cursor update and return drift" not in str(exc):
            raise
    else:
        raise ValueError("return-condition mutation escaped the helper checker")

    print(f"PASS: {profile} exact 115-byte iterator-helper object hash and relocations")
    print(f"PASS: {profile} slot-major index recurrence and bounds-panic edge")
    print(f"PASS: {profile} zero scan, early exit, cursor update and return convention")
    print(f"PASS: {profile} instruction-valid helper negative controls rejected")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: check_iterator_helper.py LINKED_ELF GRAPH_JSON CPU")
    check(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
