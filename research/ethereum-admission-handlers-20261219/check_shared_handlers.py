#!/usr/bin/env python3
"""Bind unrolled XOR/MUL/JUMP and SET handler paths to pinned linked x86-64 code.

Checks immutable original closure bytes; all nine/eight direct loads; the exact
address-construction instructions; zero-test rejection branches; bounds branches;
shared success epilogue; and the separate DEREF-to-iterator helper call edge.
The checker is a structural artifact binding, not an ISA execution proof.

Use with check_link.py and check_dispatch_prefix.py in the same CI job.
"""

from __future__ import annotations

from dataclasses import dataclass
import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys

# Reuse the pinned ELF mapping and assertion utilities from the adjacent
# dispatch audit when invoked directly from the repository root or elsewhere.
_SHARED_TOOLS = Path(__file__).resolve().parents[1] / "ethereum-admission-dispatch-20261219"
if not _SHARED_TOOLS.is_dir():
    raise RuntimeError(f"missing sibling dispatch utilities: {_SHARED_TOOLS}")
sys.path.insert(0, str(_SHARED_TOOLS))
from check_dispatch_prefix import expect, linked_closure


@dataclass(frozen=True)
class Profile:
    byte_shift: int
    reject: int
    oob: int
    oob_slot8: int
    helper_call: int
    object_sha256: str
    object_length: int


PROFILES = {
    "x86-64": Profile(
        byte_shift=0,
        reject=0x39B,
        oob=0x3E3,
        oob_slot8=0x3F0,
        helper_call=0x3C4,
        object_sha256="f9d4f7de1354adeab1a34d2150a99d1c712cfa6a16a5a2e68fc192aef1bafcf7",
        object_length=1040,
    ),
    "haswell": Profile(
        byte_shift=-4,
        reject=0x342,
        oob=0x38A,
        oob_slot8=0x397,
        helper_call=0x36B,
        object_sha256="3a364345fd108521ea97c5975f50d164b0887b98a9e018c4caba00abcd27b05c",
        object_length=951,
    ),
}

# Offsets measured relative to the original row closure (x86-64 baseline).
# Haswell has a four-byte shorter opcode gate, and identical downstream
# instruction encodings until the later KECCAK branch.
SHARED_LOADS = {
    7: 0xCE, 8: 0xE2, 9: 0xFD, 10: 0x119, 11: 0x134,
    12: 0x14C, 13: 0x167, 14: 0x18C, 15: 0x27E,
}
SET_LOADS = {
    8: 0x1B9, 9: 0x1D4, 10: 0x1F0, 11: 0x20B,
    12: 0x223, 13: 0x23E, 14: 0x263, 15: 0x27E,
}

# Every direct load has a preceding unsigned index < length check. The
# final slot-15 bound in the shared path branches on below (JB), while
# the SET path uses an ordinary JAE panic.
SHARED_BOUNDS = {
    7: (0xC5, 0xC8),
    8: (0xD9, 0xDC),
    9: (0xF4, 0xF7),
    10: (0x110, 0x113),
    11: (0x12B, 0x12E),
    12: (0x143, 0x146),
    13: (0x15E, 0x161),
    14: (0x183, 0x186),
}
SET_BOUNDS = {
    8: (0x1B0, 0x1B3),
    9: (0x1CB, 0x1CE),
    10: (0x1E7, 0x1EA),
    11: (0x202, 0x205),
    12: (0x21A, 0x21D),
    13: (0x235, 0x238),
    14: (0x25A, 0x25D),
    15: (0x275, 0x278),
}

# The precise native index-building recipes for n, pc and slots 7...15.
# All arithmetic here is structural: the Lean bounds theorems establish
# the corresponding natural-number model, not ISA-level instruction semantics.
INDEX_RECIPES = {
    0xBB: "4e8d0cc1",     # shared: r9 = pc + 8*n
    0xBF: "4c89cf",       # rdi = r9
    0xC2: "4c29c7",       # rdi = pc + 7*n
    0xED: "4b8d3cc0",    # rdi = 9*n
    0xF1: "4801cf",      # rdi += pc
    0x108: "4f8d0c80",   # r9 = 5*n
    0x10C: "4a8d3c49",   # rdi = pc + 10*n
    0x124: "4b8d3c48",   # rdi = 11*n
    0x128: "4801cf",
    0x13F: "488d3c81",   # rdi = pc + 12*n (rax = 3*n)
    0x157: "498d3c80",   # rdi = 13*n
    0x15B: "4801cf",
    0x172: "4b8d0400",   # rax = 2*n
    0x176: "49c1e004",   # r8 = 16*n
    0x17A: "4929c0",     # r8 = 14*n
    0x17D: "4c89c7",
    0x180: "4801cf",
    0x197: "4b8d3c49",   # rdi = 15*n (r9 = 5*n)
    0x19B: "4801cf",
    0x1AC: "4a8d3cc1",   # SET: rdi = pc + 8*n
    0x1C4: "4b8d3cc0",   # rdi = 9*n
    0x1C8: "4801cf",
    0x1DF: "4f8d0c80",   # r9 = 5*n
    0x1E3: "4a8d3c49",   # rdi = pc + 10*n
    0x1FB: "4b8d3c48",   # rdi = 11*n
    0x1FF: "4801cf",
    0x216: "488d3c81",   # rdi = pc + 12*n
    0x22E: "498d3c80",   # rdi = 13*n
    0x232: "4801cf",
    0x249: "4b8d0400",
    0x24D: "49c1e004",
    0x251: "4929c0",
    0x254: "4c89c7",
    0x257: "4801cf",
    0x26E: "4b8d3c49",   # rdi = 15*n
    0x272: "4801cf",
}


def near_target(body: bytes, offset: int, opcode: bytes, *, length: int = 6) -> int:
    expect(body, offset, opcode, "near branch encoding")
    if length == 6:
        displacement = struct.unpack_from("<i", body, offset + 2)[0]
    elif length == 5:
        displacement = struct.unpack_from("<i", body, offset + 1)[0]
    else:
        raise ValueError(f"unsupported near branch length: {length}")
    return offset + length + displacement


def check_body(body: bytes, cpu: str) -> None:
    profile = PROFILES[cpu]
    if len(body) != profile.object_length:
        raise ValueError(f"wrong linked closure size: {len(body)}")
    shift = profile.byte_shift

    # These are complete original instruction sections, excluding only
    # the explicitly modeled linked relocation fields.
    for offset, expected in INDEX_RECIPES.items():
        expect(body, offset + shift, bytes.fromhex(expected), "slot-index recipe")

    for path, loads, bounds in (
        ("shared", SHARED_LOADS, SHARED_BOUNDS),
        ("set", SET_LOADS, SET_BOUNDS),
    ):
        for slot, load_offset in loads.items():
            offset = load_offset + shift
            memory_cmp = bytes.fromhex(
                "4a833cca00" if path == "shared" and slot == 8
                else "48833cfa00"
            )
            expect(body, offset, memory_cmp, f"{path} slot {slot} zero-word compare")
            target = near_target(body, offset + 5, bytes.fromhex("0f85"))
            if target != profile.reject:
                raise ValueError(f"{path} slot {slot} nonzero branch does not reject")

        for slot, (cmp_offset, branch_offset) in bounds.items():
            cmp_bytes = bytes.fromhex(
                "4939f1" if path == "shared" and slot == 8 else "4839f7"
            )
            expect(body, cmp_offset + shift, cmp_bytes, f"{path} slot {slot} bounds compare")
            target = near_target(body, branch_offset + shift, bytes.fromhex("0f83"))
            expected_target = (
                profile.oob_slot8 if path == "shared" and slot == 8
                else profile.oob
            )
            if target != expected_target:
                raise ValueError(f"{path} slot {slot} out-of-bounds branch target drift")

    # Shared 15th slot is checked after a forward JB to the shared final
    # comparison; its fallthrough is a near JMP to the panic block.
    expect(body, 0x19E + shift, bytes.fromhex("4839f7"), "shared slot 15 bounds compare")
    if near_target(body, 0x1A1 + shift, bytes.fromhex("0f82")) != 0x27E + shift:
        raise ValueError("shared slot 15 in-bounds forward branch drift")
    if near_target(body, 0x1A7 + shift, bytes.fromhex("e9"), length=5) != profile.oob:
        raise ValueError("shared slot 15 panic fallthrough drift")

    # Both paths join exactly one shared success return after the final
    # slot-15 zero check, avoiding a possible late acceptance bypass.
    expect(
        body, 0x289 + shift,
        bytes.fromhex("b0014883c438c3"), "shared successful return",
    )
    expect(body, profile.reject, bytes.fromhex("31c04883c438c3"), "shared rejection")


def linked_helper_call(
    binary_path: Path, graph_path: Path, cpu: str,
    closure: bytes, closure_addr: int,
) -> None:
    profile = PROFILES[cpu]
    graph = json.loads(graph_path.read_text())
    matches = [
        (name, section) for name, section in graph["sections"].items()
        if name.startswith("_RINvYI") and "try_foldu" in name
        and section["length_bytes"] == 115
    ]
    if len(matches) != 1:
        raise ValueError("expected exactly one 115-byte iterator callee")
    helper_symbol, _ = matches[0]
    closures = [
        (name, section) for name, section in graph["sections"].items()
        if name.startswith("_RNCNv") and
        "38is_valid_encoding_of_a_leanisa_program0" in name
    ]
    if len(closures) != 1:
        raise ValueError("expected exactly one original row closure")
    _, info = closures[0]
    relevant = [
        edge for edge in info["relocations"]
        if edge["offset"] == profile.helper_call + 1
        and edge["kind"] == "R_X86_64_PLT32"
        and edge["target"] == helper_symbol
    ]
    if len(relevant) != 1:
        raise ValueError("missing exact row closure to iterator relocation")

    expect(closure, profile.helper_call, bytes.fromhex("e8"), "DEREF helper call")
    rel = struct.unpack_from("<i", closure, profile.helper_call + 1)[0]
    linked_target = closure_addr + profile.helper_call + 5 + rel
    rows = [
        line.split() for line in subprocess.check_output(
            ["nm", "-S", "--defined-only", str(binary_path)], text=True,
        ).splitlines()
    ]
    helper_addresses = [
        int(row[0], 16) for row in rows
        if len(row) == 4 and row[3] == helper_symbol and row[2] in {"t", "T"}
    ]
    if len(helper_addresses) != 1 or linked_target != helper_addresses[0]:
        raise ValueError("linked DEREF call does not reach original iterator helper")


def check(binary_path: Path, graph_path: Path, cpu: str) -> None:
    if cpu not in PROFILES:
        raise ValueError(f"unsupported CPU profile {cpu!r}")
    body, address, _, _ = linked_closure(binary_path, graph_path)
    graph = json.loads(graph_path.read_text())
    closure = next(
        section for name, section in graph["sections"].items()
        if name.startswith("_RNCNv")
        and "38is_valid_encoding_of_a_leanisa_program0" in name
    )
    original = bytes.fromhex(closure["hex"])
    expected = PROFILES[cpu].object_sha256
    if hashlib.sha256(original).hexdigest() != expected:
        raise ValueError("original compiler closure hash drift")
    check_body(body, cpu)
    linked_helper_call(binary_path, graph_path, cpu, body, address)

    # Every mutation retains valid x86 encodings. Each changes the
    # implementation's safety or acceptance semantics and must fail closed.
    profile = PROFILES[cpu]
    negatives: tuple[tuple[str, int, int, str], ...] = (
        ("shared slot 11 compare", SHARED_LOADS[11] + profile.byte_shift + 4, 1, "zero-word compare"),
        ("SET slot 13 compare", SET_LOADS[13] + profile.byte_shift + 4, 1, "zero-word compare"),
        ("shared JNE to JE", SHARED_LOADS[12] + profile.byte_shift + 6, 0x84, "near branch encoding"),
        ("SET JAE to JB", SET_BOUNDS[10][1] + profile.byte_shift + 1, 0x82, "near branch encoding"),
        ("shared successful MOV AL,0", 0x289 + profile.byte_shift + 1, 0, "shared successful return"),
    )
    for name, offset, value, reason in negatives:
        poisoned = bytearray(body)
        if poisoned[offset] == value:
            raise ValueError(f"{name}: control has no effect")
        poisoned[offset] = value
        try:
            check_body(poisoned, cpu)
        except ValueError as exc:
            if reason not in str(exc):
                raise ValueError(f"{name}: unexpected rejection {exc}") from exc
        else:
            raise ValueError(f"{name}: semantic mutation escaped the checker")

    print(f"PASS: {cpu} pinned complete original closure SHA-256 {expected}")
    print(f"PASS: {cpu} nine direct zero checks and bounds for XOR/MUL/JUMP")
    print(f"PASS: {cpu} eight direct zero checks and bounds for SET")
    print(f"PASS: {cpu} common final slot-15 check, success and rejection edges")
    print(f"PASS: {cpu} original DEREF-to-iterator linked call target")
    print(f"PASS: {cpu} five instruction-valid negative controls rejected")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        raise SystemExit("usage: check_shared_handlers.py LINKED_ELF GRAPH_JSON CPU")
    check(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3])
