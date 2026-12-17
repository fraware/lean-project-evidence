#!/usr/bin/env python3
"""Extract the original private guard from an unmodified rustc object.
Record relocation-bearing sections too; never treat unresolved bytes as linked code.
"""
import hashlib, json, re, subprocess, sys
from pathlib import Path
obj, out = map(Path, sys.argv[1:])
out.mkdir(parents=True, exist_ok=True)
nm = subprocess.check_output(["nm","-S","--defined-only",str(obj)],text=True)
name = "is_valid_encoding_of_a_leanisa_program"
rows = [line.split() for line in nm.splitlines()]
hits = [r for r in rows if len(r)==4 and r[2] in ("t","T") and r[3].startswith("_RNv") and name in r[3]]
if len(hits)!=1:
    print("matching symbol candidates:", [r for r in rows if any(name in s for s in r)])
    raise SystemExit(f"expected exactly one original function symbol, got {len(hits)}")
addr,size,_,symbol=hits[0]
section=".text."+symbol
subprocess.run(["objcopy","--dump-section",f"{section}={out/'guard.bin'}",str(obj)],check=True)
raw=(out/"guard.bin").read_bytes()
assert len(raw)==int(size,16) and int(addr,16)==0
dis=subprocess.check_output(["objdump","-d","-w","-M","intel","--section="+section,str(obj)],text=True)
rel=subprocess.check_output(["objdump","-r","--section="+section,str(obj)],text=True)
(out/"guard.dis").write_text(dis)
(out/"guard.relocs").write_text(rel)
result={"symbol":symbol,"length_bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),
        "hex":raw.hex(),"relocations":rel,"disassembly":dis}
(out/"guard.json").write_text(json.dumps(result,indent=2)+"\n")
print("ADMISSION_ARTIFACT",len(raw),result["sha256"],"relocations",len(re.findall(r"R_X86_64_\w+",rel)))
print(dis)
print(rel)
