#!/usr/bin/env python3
"""Extract the original guard's directly reachable code sections.
Record unresolved relocations and fail closed on missing private callees.
The report is an object-level dependency inventory, not a proof of all paths.
"""
import json, hashlib, subprocess, re, sys
from pathlib import Path
obj, out = map(Path, sys.argv[1:])
out.mkdir(parents=True, exist_ok=True)
nm=subprocess.check_output(["nm","-S","--defined-only",str(obj)],text=True)
symbols={r[3]:int(r[1],16) for r in (line.split() for line in nm.splitlines()) if len(r)==4 and r[2] in ("t","T")}
matches=[s for s in symbols if s.startswith("_RNv") and "38is_valid_encoding_of_a_leanisa_program" in s]
assert len(matches)==1,matches
root=matches[0]
queue=[root]
sections={}
while queue:
    sym=queue.pop(0)
    if sym in sections: continue
    section=".text."+sym
    path=out/f"{len(sections):02d}.bin"
    subprocess.run(["objcopy","--dump-section",f"{section}={path}",str(obj)],check=True)
    raw=path.read_bytes()
    assert len(raw)==symbols[sym]
    dis=subprocess.check_output(["objdump","-d","-w","-M","intel","--section="+section,str(obj)],text=True)
    rel=subprocess.check_output(["objdump","-r","--section="+section,str(obj)],text=True)
    edges=[]
    for line in rel.splitlines():
        m=re.match(r"^([0-9a-f]+)\s+(R_X86_64_\w+)\s+(\S+)",line)
        if not m: continue
        target=re.split(r"(?=[+-]0x)",m[3])[0]
        if target.startswith(".text."): target=target[6:]
        edges.append({"offset":int(m[1],16),"kind":m[2],"target":target})
        if target in symbols and target not in sections and target not in queue: queue.append(target)
    sections[sym]={"length_bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),"hex":raw.hex(),"relocations":edges,"disassembly":dis}
    print("REACHABLE",sym,len(raw),sections[sym]["sha256"],"relocations",len(edges))
    print(dis)
    print(rel)
assert any("is_valid_encoding_of_a_leanisa_program0" in s for s in sections),list(sections)
(out/"graph.json").write_text(json.dumps({"root":root,"sections":sections},indent=2)+"\n")
(out/"symbol.txt").write_text(root+"\n")
