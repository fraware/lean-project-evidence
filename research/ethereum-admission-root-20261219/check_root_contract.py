#!/usr/bin/env python3
"""Qualify the original 143-byte native admission root loop and Rust ABI.

Recognizes pinned baseline XOR or Haswell POPCNT shape tests; the exact Rust
slice pointer/length captures; the original row-closure call; AL-based
rejection; counter advance; loop back edge; callee-saved register restore;
and every exit. Rejects valid-instruction mutations that change those
semantics. This is a fixed-artifact structural check, not an ISA proof.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import struct
import subprocess
import sys

TOOLS=Path(__file__).resolve().parents[1] / "ethereum-admission-dispatch-20261219"
if not TOOLS.is_dir():
    raise RuntimeError("pinned ELF utilities missing")
sys.path.insert(0,str(TOOLS))
from check_dispatch_prefix import expect, file_offset, load_segments  # noqa: E402

PROFILES={
 "x86-64":{
    "hash":"21400ecde27a05d9c0ad151eec91b4ae51f05b81eae545cf53b45ce16406ca51",
    "shape":0x14,"low":0x23,"cap":0x2a,"capture":0x3b,
    "n_bound":0x39, "env_begin":0x3b,"n_guard":0x4f,
    "windows":{
      0x14:("498d47ff","power predecessor"),
      0x18:("4c89f9","power source"),
      0x1b:("4831c1","XOR power of two"),
      0x1e:("4839c1","power compare"),
    },
    "reject_branch":(0x21,"76",0x7b),
    "n_bound_branch":(0x39,"75",0x7b),
    "n_zero_branch":(0x52,"74",0x7d),
 },
 "haswell":{
    "hash":"ce19f248ba9762cfb66b081e221a0fdeb548397ea70b6154dd4fe2535e4d3bd9",
    "shape":0x14,"low":0x1e,"cap":0x25,"capture":0x36,
    "n_bound":0x34, "env_begin":0x36,"n_guard":0x4a,
    "windows":{
      0x14:("f3490fb8c7","POPCNT power"),
      0x19:("83f801","power compare"),
    },
    "reject_branch":(0x1c,"75",0x7b),
    "n_bound_branch":(0x34,"75",0x7b),
    "n_zero_branch":(0x4d,"74",0x7d),
 },
}

COMMON={
 0x00:("4157","save r15"),
 0x02:("4156","save r14"),
 0x04:("53","save rbx"),
 0x05:("4883ec20","root stack allocation"),
 0x09:("4989f7","load input length"),
 0x0c:("49c1ef04","word-to-row shift"),
 0x10:("4c893c24","store row count"),
 0x60:("4c89f7","row closure environment argument"),
 0x63:("4889de","pc argument"),
 0x66:("e8","root-to-row call"),
 0x6b:("84c0","callee AL return test"),
 0x6f:("48ffc3","pc increment"),
 0x72:("4939df","row-count loop bound"),
 0x77:("b001","successful return"),
 0x79:("eb02","join return epilogue"),
 0x7b:("31c0","failed return"),
 0x7d:("4883c420","stack restore"),
 0x81:("5b","restore rbx"),
 0x82:("415e","restore r14"),
 0x84:("415f","restore r15"),
 0x86:("c3","ret"),
 0x87:("4c39fb","early failure row count comparison"),
 0x8a:("0f93c0","early failure SETAE AL"),
 0x8d:("ebee","early failure join"),
}

def short_target(body:bytes,pos:int,opcode:bytes,label:str)->int:
    expect(body,pos,opcode,label)
    return pos+len(opcode)+1+struct.unpack_from("<b",body,pos+len(opcode))[0]

def check_body(body:bytes,cpu:str)->None:
    p=PROFILES[cpu]
    if len(body)!=143:
        raise ValueError(f"root function extent drift {len(body)}")
    for pos,(op,label) in COMMON.items():
        expect(body,pos,bytes.fromhex(op),label)
    for pos,(op,label) in p["windows"].items():
        expect(body,pos,bytes.fromhex(op),label)

    low=p["low"]
    expect(body,low,bytes.fromhex("40f6c60f"),"low nibble shape")
    expect(body,low+4,bytes.fromhex("0f94c0"),"aligned length SETE")
    cap=p["cap"]
    expect(body,cap,bytes.fromhex("4981ff01000040"),"row count bound")
    expect(body,cap+7,bytes.fromhex("0f92c1"),"unsigned cap result")
    expect(body,cap+10,bytes.fromhex("20c180f901"),"aligned and cap decision")

    capture=p["capture"]
    expect(body,capture,bytes.fromhex("48897c2408"),"slice pointer capture")
    expect(body,capture+5,bytes.fromhex("4889742410"),"slice length capture")
    expect(body,capture+10,bytes.fromhex("4889e0"),"row count pointer setup")
    expect(body,capture+13,bytes.fromhex("4889442418"),"row count pointer capture")
    expect(body,capture+18,bytes.fromhex("b001"),"initial result")
    expect(body,p["n_guard"],bytes.fromhex("4d85ff"),"positive row-count guard")
    expect(body,p["n_guard"]+5,bytes.fromhex("31db"),"pc starts zero")
    expect(body,p["n_guard"]+7,bytes.fromhex("4c8d742408"),"environment pointer")

    for pos,opcode,target in (p["reject_branch"],p["n_bound_branch"],p["n_zero_branch"],
                              (0x6d,"74",0x87),(0x75,"75",0x60)):
        if short_target(body,pos,bytes.fromhex(opcode),"root control flow")!=target:
            raise ValueError(f"root conditional branch +{pos:#x} target drift")

    if short_target(body,0x79,bytes.fromhex("eb"),"successful return jump")!=0x7d:
        raise ValueError("success epilogue jump drift")
    if short_target(body,0x8d,bytes.fromhex("eb"),"early failure return jump")!=0x7d:
        raise ValueError("failure epilogue jump drift")

def check(binary_path:Path, graph_path:Path,cpu:str)->None:
    if cpu not in PROFILES:
        raise ValueError(f"unsupported compiler target: {cpu}")
    p=PROFILES[cpu]
    raw=binary_path.read_bytes()
    graph=json.loads(graph_path.read_text())
    name=graph["root"]
    original_section=graph["sections"][name]
    original=bytes.fromhex(original_section["hex"])
    if hashlib.sha256(original).hexdigest()!=p["hash"] or len(original)!=143:
        raise ValueError("original root SHA-256 or symbol extent drift")
    reloc=original_section["relocations"]
    if len(reloc)!=1 or reloc[0]["offset"]!=0x67 or reloc[0]["kind"]!="R_X86_64_PLT32":
        raise ValueError("root call relocation inventory drift")
    rows=[line.split() for line in subprocess.check_output(
        ["nm","-S","--defined-only",str(binary_path)],text=True).splitlines()]
    matching=[row for row in rows if len(row)==4 and row[3]==name]
    if len(matching)!=1:
        raise ValueError("root symbol absent or duplicated")
    addr,size=(int(x,16) for x in matching[0][:2])
    if size!=143:
        raise ValueError("linked root function extent drift")
    offset=file_offset(load_segments(raw),addr,size)
    body=raw[offset:offset+size]
    for i,(current,pinned) in enumerate(zip(body,original)):
        if i not in range(0x67,0x6b) and current!=pinned:
            raise ValueError(f"linked root compiler byte drift at +{i:#x}")
    check_body(body,cpu)

    # Root-to-original-row-closure relocation target.
    row_symbol=reloc[0]["target"]
    dest=[int(row[0],16) for row in rows if len(row)==4 and row[3]==row_symbol]
    if len(dest)!=1:
        raise ValueError("linked row-closure target absent or ambiguous")
    displacement=struct.unpack_from("<i",body,0x67)[0]
    if addr+0x6b+displacement!=dest[0]:
        raise ValueError("root call target differs from the original row closure")

    # Instruction-valid semantic mutations. Only the specific expected
    # instruction check is accepted as evidence of rejection.
    mutations=[
        ("low nibble shape",p["low"]+3,0x0e),
        ("row count bound",p["cap"]+3,0x02),
        ("slice pointer capture",p["capture"]+4,0x10),
        ("pc argument",0x65,0xc6),
        ("callee AL return test",0x6c,0xc8),
        ("root control flow",0x6d,0x75),
        ("pc increment",0x71,0xcb),
        ("successful return",0x78,0x00),
    ]
    for label,i,new in mutations:
        copy=bytearray(body)
        if copy[i]==new:
            raise ValueError(f"no-op root mutation: {label}")
        copy[i]=new
        try:
            check_body(copy,cpu)
        except ValueError as exc:
            if label not in str(exc):
                raise ValueError(f"{label}: wrong rejection cause {exc}") from exc
        else:
            raise ValueError(f"semantic root mutation escaped: {label}")
    print(f"PASS: {cpu} exact original 143-byte admission root SHA-256")
    print(f"PASS: {cpu} slice arguments, frame, shape/size decisions")
    print(f"PASS: {cpu} original row-closure call and AL control-flow loop")
    print(f"PASS: {cpu} every root return, stack restore and saved register")
    print(f"PASS: {cpu} eight valid-encoding root mutations rejected")

if __name__=="__main__":
    if len(sys.argv)!=4:
        raise SystemExit("usage: check_root_contract.py EXECUTABLE GRAPH_JSON CPU")
    check(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3])
