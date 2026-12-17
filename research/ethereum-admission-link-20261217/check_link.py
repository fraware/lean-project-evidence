#!/usr/bin/env python3
"""Compare linked function bodies to their original object sections.
For the root, permit only the recorded relocation bytes to differ.
"""
import json, re, struct, subprocess, sys
from pathlib import Path
binary, graph_path = map(Path, sys.argv[1:])
raw=binary.read_bytes()
assert raw[:6]==b"\x7fELF\x02\x01"
graph=json.loads(graph_path.read_text())
phoff=struct.unpack_from("<Q",raw,32)[0]
entsize,n=struct.unpack_from("<HH",raw,54)
segments=[struct.unpack_from("<IIQQQQQQ",raw,phoff+i*entsize) for i in range(n)]
rows=[l.split() for l in subprocess.check_output(["nm","-S","--defined-only",str(binary)],text=True).splitlines()]
for name,info in graph["sections"].items():
    hits=[r for r in rows if len(r)==4 and r[3]==name and r[2] in ("t","T")]
    if len(hits)!=1:
        raise SystemExit(f"missing or merged linked section {name}: {hits}")
    addr,size=(int(s,16) for s in hits[0][:2])
    assert size==info["length_bytes"],(name,size,info["length_bytes"])
    [seg]=[s for s in segments if s[0]==1 and s[1]&1 and not s[1]&2 and s[3]<=addr and addr+size<=s[3]+s[5]]
    off=seg[2]+addr-seg[3]
    actual=raw[off:off+size]
    original=bytes.fromhex(info["hex"])
    ignored=set()
    for edge in info["relocations"]:
        kind=edge["kind"]
        width=8 if kind=="R_X86_64_64" else 4 if kind in {"R_X86_64_PC32","R_X86_64_PLT32","R_X86_64_GOTPCREL","R_X86_64_GOTPCRELX","R_X86_64_REX_GOTPCRELX"} else None
        if width is None: raise ValueError(f"unhandled relocation {kind}")
        ignored.update(range(edge["offset"],edge["offset"]+width))
    differences=[i for i,(a,b) in enumerate(zip(actual,original)) if a!=b and i not in ignored]
    assert not differences,(name,differences)
    print("PASS: linked bytes outside recorded relocation fields",name,size,len(ignored))
# Check the root's sole direct call lands on the original closure, not a stub.
root=graph["root"]
root_row=next(r for r in rows if len(r)==4 and r[3]==root)
root_addr=int(root_row[0],16)
root_info=graph["sections"][root]
[edge]=root_info["relocations"]
assert edge["kind"]=="R_X86_64_PLT32"
target_row=next(r for r in rows if len(r)==4 and r[3]==edge["target"])
seg=next(s for s in segments if s[0]==1 and s[3]<=root_addr and root_addr+root_info["length_bytes"]<=s[3]+s[5])
off=seg[2]+root_addr-seg[3]+edge["offset"]
assert raw[off-1]==0xe8
disp=struct.unpack_from("<i",raw,off)[0]
assert root_addr+edge["offset"]+4+disp==int(target_row[0],16)
print("PASS: root call resolves to the exact original row closure")
