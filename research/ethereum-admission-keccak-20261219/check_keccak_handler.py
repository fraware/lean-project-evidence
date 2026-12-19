#!/usr/bin/env python3
"""Verify the inlined KECCAK gate in both original linked row closures.

The baseline compiler emits SWAR population count; Haswell emits POPCNT.
All crucial bit tests, mode accumulation, rejection branches, the high-bit
limit, the final slot-15 load and SETE are identified by exact instructions.
The whole original closure is also pinned by SHA-256, with zero relocations
inside the inlined KECCAK block. This is structural evidence, not an ISA proof.
"""
from __future__ import annotations

import hashlib
import json
from pathlib import Path
import struct
import sys

TOOLS=Path(__file__).resolve().parents[1] / "ethereum-admission-dispatch-20261219"
if not TOOLS.is_dir():
    raise RuntimeError("pinned ELF tools missing")
sys.path.insert(0,str(TOOLS))
from check_dispatch_prefix import expect, linked_closure  # noqa: E402

PROFILES={
  "x86-64":{
    "start":0x290,"end":0x36b,"return":0x366,"panic":0x3e3,
    "hash":"f9d4f7de1354adeab1a34d2150a99d1c712cfa6a16a5a2e68fc192aef1bafcf7",
    "len":1040,
    "windows":{
      0x2ad:("4189f941f7d1","complement low flags"),
      0x2b3:("4889f848c1e805","shift mode bits"),
      0x2c1:("49bb5555555555555501","SWAR mode count mask 1"),
      0x2d1:("49ba3333333333333333","SWAR mode count mask 2"),
      0x2f5:("48b80f0f0f0f0f0f0f0f","SWAR mode count mask 3"),
      0x302:("49bb0101010101010101","SWAR mode count multiplier"),
      0x310:("49c1eb38","SWAR mode count high byte"),
      0x314:("4189fa41c1ea034183e201","state-mode bit"),
      0x31f:("0fbae704","bit-four carry"),
      0x323:("4511da","accumulate state/two/place modes"),
      0x326:("31c0","default failed return"),
      0x328:("41f6c105","disallowed bit pair"),
      0x32e:("4189f94183e10a","layout mask"),
      0x335:("4183f902","layout reject value"),
      0x33b:("4881ffff1f0000","high-bit bound"),
      0x344:("4183fa01","exactly one mode"),
      0x34a:("4b8d0480488d3c404801cf","slot15 index"),
      0x35e:("48833cfa00","slot15 zero"),
      0x363:("0f94c0","slot15 result"),
      0x366:("4883c438c3","exit stack and return"),
    },
    "short_branches":[(0x32c,0x366),(0x339,0x366),
                       (0x342,0x366),(0x348,0x366)],
    "short_opcodes":["74","74","77","75"],
    "bound_branch":(0x355,0x3e3),
    "slot15":0x35e,
    "return_sete":0x363,
    "mutations":[
      (0x322,3,"bit-four carry"),
      (0x32b,4,"disallowed bit pair"),
      (0x334,11,"layout mask"),
      (0x33e,254,"high-bit bound"),
      (0x347,2,"exactly one mode"),
      (0x362,1,"slot15 zero"),
      (0x364,0x95,"slot15 result"),
      (0x2c3,0x54,"SWAR mode count mask 1"),
    ],
  },
  "haswell":{
    "start":0x28c,"end":0x312,"return":0x30d,"panic":0x38a,
    "hash":"3a364345fd108521ea97c5975f50d164b0887b98a9e018c4caba00abcd27b05c",
    "len":951,
    "windows":{
      0x2a9:("4189fa41f7d2","complement low flags"),
      0x2af:("4889f848c1e805","shift mode bits"),
      0x2b6:("f3480fb8c0","POPCNT mode count"),
      0x2bb:("4189f941c1e9034183e101","state-mode bit"),
      0x2c6:("0fbae704","bit-four carry"),
      0x2ca:("4111c1","accumulate state/two/place modes"),
      0x2cd:("31c0","default failed return"),
      0x2cf:("41f6c205","disallowed bit pair"),
      0x2d5:("4189fa4183e20a","layout mask"),
      0x2dc:("4183fa02","layout reject value"),
      0x2e2:("4881ffff1f0000","high-bit bound"),
      0x2eb:("4183f901","exactly one mode"),
      0x2f1:("4b8d0480488d3c404801cf","slot15 index"),
      0x305:("48833cfa00","slot15 zero"),
      0x30a:("0f94c0","slot15 result"),
      0x30d:("4883c438c3","exit stack and return"),
    },
    "short_branches":[(0x2d3,0x30d),(0x2e0,0x30d),
                       (0x2e9,0x30d),(0x2ef,0x30d)],
    "short_opcodes":["74","74","77","75"],
    "bound_branch":(0x2fc,0x38a),
    "slot15":0x305,
    "return_sete":0x30a,
    "mutations":[
      (0x2c9,3,"bit-four carry"),
      (0x2d2,4,"disallowed bit pair"),
      (0x2db,11,"layout mask"),
      (0x2e5,254,"high-bit bound"),
      (0x2ee,2,"exactly one mode"),
      (0x309,1,"slot15 zero"),
      (0x30b,0x95,"slot15 result"),
      (0x2ba,0xc1,"POPCNT mode count"),
    ],
  }
}

START_COMMON=[
  (0x00,"4c89c7","shifted slot index"),
  (0x03,"48c1e704","shifted slot index"),
  (0x07,"4c29c7","slot14 subtract"),
  (0x0a,"4c29c7","slot14 subtract"),
  (0x0d,"4801cf","add program counter"),
  (0x10,"4839f7","slot14 bounds compare"),
  (0x19,"488b3cfa","slot14 flag load"),
]

def near_target(body:bytes, offset:int, opcode:bytes, label:str)->int:
    expect(body,offset,opcode,label)
    return offset+len(opcode)+4+struct.unpack_from("<i",body,offset+len(opcode))[0]

def short_target(body:bytes, offset:int, opcode:bytes, label:str)->int:
    expect(body,offset,opcode,label)
    return offset+len(opcode)+1+struct.unpack_from("<b",body,offset+len(opcode))[0]

def check_body(body:bytes,cpu:str)->None:
    p=PROFILES[cpu]
    if len(body)!=p["len"]:
        raise ValueError("linked KECCAK closure length drift")
    start=p["start"]
    for delta,hex_bytes,label in START_COMMON:
        expect(body,start+delta,bytes.fromhex(hex_bytes),label)
    if near_target(body,start+0x13,bytes.fromhex("0f83"),"slot14 panic branch")!=p["panic"]:
        raise ValueError("slot14 panic target drift")
    for pos,(bytes_hex,label) in p["windows"].items():
        expect(body,pos,bytes.fromhex(bytes_hex),label)
    for (pos,target),opcode in zip(p["short_branches"],p["short_opcodes"]):
        if short_target(body,pos,bytes.fromhex(opcode),"KECCAK flag rejection")!=target:
            raise ValueError("flag rejection branch target drift")
    pos,target=p["bound_branch"]
    if near_target(body,pos,bytes.fromhex("0f83"),"slot15 panic branch")!=target:
        raise ValueError("slot15 panic target drift")

def check(binary_path:Path, graph_path:Path,cpu:str)->None:
    if cpu not in PROFILES:
        raise ValueError(f"unknown pinned target {cpu}")
    p=PROFILES[cpu]
    body,_,_,_=linked_closure(binary_path,graph_path)
    graph=json.loads(graph_path.read_text())
    hits=[sect for name,sect in graph["sections"].items()
          if name.startswith("_RNCNv") and
          "38is_valid_encoding_of_a_leanisa_program0" in name]
    if len(hits)!=1:
        raise ValueError("ambiguous original row closure")
    original=bytes.fromhex(hits[0]["hex"])
    if hashlib.sha256(original).hexdigest()!=p["hash"]:
        raise ValueError("pinned compiler artifact hash drift")
    if body[p["start"]:p["end"]]!=original[p["start"]:p["end"]]:
        raise ValueError("linked KECCAK block bytes differ from original object")
    if any(p["start"]<=edge["offset"]<p["end"]
           for edge in hits[0]["relocations"]):
        raise ValueError("unexpected relocation inside inlined KECCAK block")
    check_body(body,cpu)

    # Every mutation preserves a valid instruction encoding and changes its
    # semantic effect. Fail on the specific instruction, not a generic hash.
    for i,new,label in p["mutations"]:
        changed=bytearray(body)
        if changed[i]==new:
            raise ValueError(f"no-op negative control: {label}")
        changed[i]=new
        try:
            check_body(changed,cpu)
        except ValueError as exc:
            if label not in str(exc):
                raise ValueError(f"{label}: unexpected rejection {exc}") from exc
        else:
            raise ValueError(f"semantic KECCAK mutation escaped: {label}")
    print(f"PASS: {cpu} pinned inlined KECCAK compiler block and no relocation")
    print(f"PASS: {cpu} mode popcount, BT/ADC, masks, bound and all rejection branches")
    print(f"PASS: {cpu} slot14 flag and slot15 spare checks with correct return")
    print(f"PASS: {cpu} eight valid-encoding KECCAK mutations rejected")

if __name__=="__main__":
    if len(sys.argv)!=4:
        raise SystemExit("usage: check_keccak_handler.py EXECUTABLE GRAPH_JSON CPU")
    check(Path(sys.argv[1]),Path(sys.argv[2]),sys.argv[3])
