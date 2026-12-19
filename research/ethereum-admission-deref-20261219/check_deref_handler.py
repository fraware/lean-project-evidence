#!/usr/bin/env python3
"""Bind the 101-byte original DEREF handler to its exact linked code.

Both pinned LLVM profiles have the same object-level DEREF block. Its only
relocation is the 32-bit displacement of the call to the original iterator.
We check the block, both mode loads and all branches, the [9,16) call frame,
the resolved helper target, and the final AL bit inversion. We intentionally
make no universal x86-64 execution-semantics claim.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import struct
import sys

TOOLS = Path(__file__).resolve().parents[1] / "ethereum-admission-dispatch-20261219"
HANDLERS = Path(__file__).resolve().parents[1] / "ethereum-admission-handlers-20261219"
if not TOOLS.is_dir() or not HANDLERS.is_dir():
    raise RuntimeError("pinned companion checker directories missing")
sys.path.insert(0, str(TOOLS))
sys.path.insert(0, str(HANDLERS))
from check_dispatch_prefix import expect, linked_closure  # noqa: E402
from check_shared_handlers import linked_helper_call  # noqa: E402

BLOCK = bytes.fromhex(
    "4a8d3cc14889f84c29c04839f00f83820000004839f77360"
    "488b0cc2488b04fa4885c974124883f90175054885c0740d"
    "31c04883c438c34883f80273f348c744240809000000"
    "48c744241010000000488d7c2408488d742418e800000000"
    "34014883c438c3"
)
assert len(BLOCK) == 101

PROFILE = {
    "x86-64": {
        "start": 0x36B, "reject": 0x39B, "success": 0x3A8,
        "zero_branch": 0x3A2, "panic": 0x3E3, "panic7": 0x400,
        "hash": "f9d4f7de1354adeab1a34d2150a99d1c712cfa6a16a5a2e68fc192aef1bafcf7",
        "len": 1040,
    },
    "haswell": {
        "start": 0x312, "reject": 0x342, "success": 0x34F,
        "zero_branch": 0x349, "panic": 0x38A, "panic7": 0x3A7,
        "hash": "3a364345fd108521ea97c5975f50d164b0887b98a9e018c4caba00abcd27b05c",
        "len": 951,
    },
}

def small_jump(body: bytes, pos: int, opcode: bytes, label: str) -> int:
    expect(body, pos, opcode, label)
    displacement = struct.unpack_from("<b", body, pos + len(opcode))[0]
    return pos + len(opcode) + 1 + displacement

def near_jump(body: bytes, pos: int, opcode: bytes, label: str) -> int:
    expect(body, pos, opcode, label)
    displacement = struct.unpack_from("<i", body, pos + len(opcode))[0]
    return pos + len(opcode) + 4 + displacement

def check_block(body: bytes, cpu: str) -> None:
    p = PROFILE[cpu]
    start = p["start"]
    if len(body) != p["len"]:
        raise ValueError("whole linked closure size drift")
    b = body[start:start+len(BLOCK)]
    if len(b) != len(BLOCK):
        raise ValueError("truncated DEREF handler")
    # Important exact machine instructions, corresponding to the Rust source.
    expect(b, 0x00, bytes.fromhex("4a8d3cc1"), "slot-8 index")
    expect(b, 0x04, bytes.fromhex("4889f84c29c0"), "slot-7 index")
    expect(b, 0x07, bytes.fromhex("4c29c0"), "slot-7 index difference")
    expect(b, 0x0A, bytes.fromhex("4839f0"), "slot-7 bounds")
    if near_jump(b, 0x0D, bytes.fromhex("0f83"), "slot-7 panic branch") != p["panic7"]-start:
        raise ValueError("slot-7 panic target drift")
    expect(b, 0x13, bytes.fromhex("4839f7"), "slot-8 bounds")
    if small_jump(b, 0x16, bytes.fromhex("73"), "slot-8 panic branch") != p["panic"]-start:
        raise ValueError("slot-8 panic target drift")
    expect(b, 0x18, bytes.fromhex("488b0cc2"), "slot-7 mode load")
    expect(b, 0x1C, bytes.fromhex("488b04fa"), "slot-8 mode load")
    expect(b, 0x20, bytes.fromhex("4885c9"), "test f_pc zero")
    if small_jump(b, 0x23, bytes.fromhex("74"), "f_pc zero branch") != p["zero_branch"]-start:
        raise ValueError("f_pc zero path target drift")
    expect(b, 0x25, bytes.fromhex("4883f901"), "f_pc equals one")
    if small_jump(b, 0x29, bytes.fromhex("75"), "f_pc one rejection") != p["reject"]-start:
        raise ValueError("f_pc one rejection target drift")
    expect(b, 0x2B, bytes.fromhex("4885c0"), "f_fp zero")
    if small_jump(b, 0x2E, bytes.fromhex("74"), "mode (1,0) accepted") != p["success"]-start:
        raise ValueError("mode (1,0) target drift")
    expect(b, 0x30, bytes.fromhex("31c04883c438c3"), "invalid DEREF rejection")
    expect(b, 0x37, bytes.fromhex("4883f802"), "f_fp less than two")
    if small_jump(b, 0x3B, bytes.fromhex("73"), "f_fp >=2 rejection") != p["reject"]-start:
        raise ValueError("f_fp >=2 rejection target drift")
    expect(b, 0x3D, bytes.fromhex("48c744240809000000"), "iterator start=9")
    expect(b, 0x46, bytes.fromhex("48c744241010000000"), "iterator exclusive end=16")
    expect(b, 0x4F, bytes.fromhex("488d7c2408"), "range pointer argument")
    expect(b, 0x54, bytes.fromhex("488d742418"), "environment pointer argument")
    expect(b, 0x59, bytes.fromhex("e8"), "linked iterator call")
    expect(b, 0x5E, bytes.fromhex("3401"), "invert helper stop bit")
    expect(b, 0x60, bytes.fromhex("4883c438c3"), "stack restore and return")
    # Exactly four bytes may differ from the original unlinked block:
    # the relocation-bearing call's rel32 displacement.
    for i, (actual, original) in enumerate(zip(b, BLOCK)):
        if i not in range(0x5A,0x5E) and actual != original:
            raise ValueError(f"DEREF opcode byte mismatch at +{i:#x}")

def check(binary_path: Path, graph_path: Path, cpu: str) -> None:
    if cpu not in PROFILE:
        raise ValueError(f"unsupported CPU target {cpu}")
    p = PROFILE[cpu]
    body, address, _, _ = linked_closure(binary_path, graph_path)
    graph=json.loads(graph_path.read_text())
    matches=[(name,section) for name,section in graph["sections"].items()
             if name.startswith("_RNCNv") and
             "38is_valid_encoding_of_a_leanisa_program0" in name]
    if len(matches) != 1:
        raise ValueError("ambiguous original DEREF closure")
    original=bytes.fromhex(matches[0][1]["hex"])
    if hashlib.sha256(original).hexdigest()!=p["hash"]:
        raise ValueError("original compiler section SHA drift")
    if original[p["start"]:p["start"]+len(BLOCK)] != BLOCK:
        raise ValueError("DEREF block mismatch in unlinked compiler object")
    reloc=matches[0][1]["relocations"]
    hits=[e for e in reloc if e["offset"] == p["start"] + 0x5A]
    if len(hits)!=1 or hits[0]["kind"]!="R_X86_64_PLT32":
        raise ValueError("DEREF call relocation missing or changed")
    check_block(body,cpu)
    linked_helper_call(binary_path,graph_path,cpu,body,address)

    # All mutations are valid instruction encodings and preserve the block's
    # size. Rejection reasons are exact to avoid vacuous negative controls.
    mutations=[
        ("accept f_pc=2",0x28,2,"f_pc equals one"),
        ("accept f_fp=2",0x3A,3,"f_fp less than two"),
        ("invert f_pc zero branch",0x23,0x75,"f_pc zero branch"),
        ("invert f_pc=1 branch",0x29,0x74,"f_pc one rejection"),
        ("invert f_fp>=2 branch",0x3B,0x72,"f_fp >=2 rejection"),
        ("scan from slot 8",0x42,8,"iterator start=9"),
        ("scan to slot 15",0x4B,15,"iterator exclusive end=16"),
        ("skip invert stop bit",0x5F,0,"invert helper stop bit"),
    ]
    for name,i,new,expected in mutations:
        copy=bytearray(body)
        idx=p["start"]+i
        if copy[idx] == new:
            raise ValueError(f"no-op mutation {name}")
        copy[idx]=new
        try:
            check_block(copy,cpu)
        except ValueError as exc:
            if expected not in str(exc):
                raise ValueError(f"{name}: wrong rejection cause {exc}") from exc
        else:
            raise ValueError(f"unsafe DEREF mutation escaped: {name}")
    print(f"PASS: {cpu} full original closure pinned SHA256 {p['hash']}")
    print(f"PASS: {cpu} 101-byte identical DEREF mode and range block")
    print(f"PASS: {cpu} mode (0,0)/(0,1)/(1,0), 2 bounds, rejection branches")
    print(f"PASS: {cpu} range [9,16), original linked helper call and AL inversion")
    print(f"PASS: {cpu} eight instruction-valid DEREF mutations rejected")

if __name__=="__main__":
    if len(sys.argv)!=4:
        raise SystemExit("usage: check_deref_handler.py EXECUTABLE GRAPH_JSON CPU")
    check(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3])
