"""Add platform checks to the generated P5.29 GDB observer, before execution."""
import json
from pathlib import Path
import re
import subprocess
import sys
import textwrap


def layout(elf):
    def lines(flag):
        return subprocess.check_output(["readelf", flag, str(elf)], text=True).splitlines()

    [entry] = [int(s.split()[1], 16) for s in lines("-Ws")
               if s.endswith(" __leanvm_proved_vm_verify")]
    sections = {}
    for line in lines("-SW"):
        fields = re.sub(r"^\s*\[\s*\d+\]\s+", "", line).split()
        if fields and fields[0] in (".text", ".rodata"):
            name, kind, va, off, size = fields[:5]
            if kind != "PROGBITS" or name in sections:
                raise ValueError(line)
            sections[name] = [int(v, 16) for v in (va, off, size)]
    checker = Path("p4-elf-original-check.log").read_text()
    got = {name:int(loc,16) for name,loc in
           re.findall(r"^  got\s+(\w+): (0x[0-9a-f]+)$",checker,re.M)}
    tables = [(name,int(loc,16),int(n)) for name,loc,n in
              re.findall(r"^  rodata (\S+): (0x[0-9a-f]+) \((\d+) B\)$",checker,re.M)]
    if set(got) != {"memcpy","memset"} or set(sections) != {".text",".rodata"} or len(tables) != 22:
        raise ValueError("unexpected image layout")
    targets = {}
    for name,slot in got.items():
        [symbol] = [int(s.split()[1],16) for s in lines("-Ws")
                    if s.endswith(" __leanvm_proved_vm_"+name)]
        [addend] = [int(r[3],16) for r in map(str.split,lines("-Wr"))
                    if len(r) == 4 and r[2] == "R_X86_64_RELATIVE" and int(r[0],16) == slot]
        if addend != symbol:
            raise ValueError("wrong relocation")
        targets[name] = symbol
    return dict(entry=entry, sections=sections, got=got, targets=targets, tables=tables)


PROBE = r"""
def probe532():
    spec = json.loads(Path("layout532.json").read_text())
    image = lib_path.read_bytes()
    base = rip - spec["entry"]
    check(base > 0 and base % 4096 == 0, "load bias")
    areas = dict(regions)
    areas.update(proof=(proof_ptr, proof_len), stack=(rsp-18768, 18776))
    check(mapped(rsp-18768, 18776, True), "stack span")
    check(initial_df == 0, "direction flag")
    pid = gdb.selected_inferior().pid
    maps = []
    for line in Path(f"/proc/{pid}/maps").read_text().splitlines():
        bounds, perms, offset, dev, inode, *path = line.split()
        lo, hi = (int(x,16) for x in bounds.split("-"))
        maps.append((lo,hi,perms,int(offset,16),int(inode),path))

    def region(p, n):
        [row] = [r for r in maps if r[0] <= p and p+n <= r[1]]
        return row

    def executable(p):
        return "x" in region(p,1)[2]

    check(executable(return_addr), "nonexecutable return")
    sections = {}
    for name,(va,offset,n) in spec["sections"].items():
        addr = base + va
        lo,_,perms,off,inode,_ = region(addr,n)
        check(inode == lib_path.stat().st_ino and off+addr-lo == offset, name+" mapping")
        check("r" in perms and "w" not in perms and ("x" in perms) == (name == ".text"), name)
        actual = bytes(read(addr,n))
        check(n > 0 and actual == image[offset:offset+n], name+" mismatch")
        sections[name] = hashlib.sha256(actual).hexdigest()
        areas[name] = (addr,n)
    ro, length = areas[".rodata"]
    for name,offset,n in spec["tables"]:
        check(ro <= base+offset and base+offset+n <= ro+length and n>0, name+" outside .rodata")
    targets = {}
    for name,va in spec["got"].items():
        addr = base + va
        row = region(addr,8)
        check(row[4] == lib_path.stat().st_ino and "r" in row[2] and "w" not in row[2], "GOT mapping")
        target, = struct.unpack("<Q",read(addr,8))
        check(target == base + spec["targets"][name] and executable(target), "proved target")
        areas[name] = (addr,8)
        targets[name] = target
    spans = sorted((p,p+n,k) for k,(p,n) in areas.items())
    check(all(0 < p < e < 2**64 for p,e,_ in spans), "range")
    check(all(a[1] <= b[0] for a,b in zip(spans,spans[1:])), "alias")
    data = dict(pid=pid, thread=thread, pc=rip, bias=base, rsp=rsp, rdi=ctx_ptr,
                ret=return_addr, retBytes=bytes(read(rsp,8)).hex(), df=initial_df,
                words=ctx, areas=areas, sections=sections, targets=targets,
                gotBytes={name:bytes(read(areas[name][0],8)).hex() for name in targets},
                sha256=hashlib.sha256(image).hexdigest())
    Path(f"platform532.{i}.json").write_text(json.dumps(data,indent=2))
    print("PASS 532 platform",pid,i,len(spans),flush=True)

probe532()
"""


if __name__ == "__main__":
    Path("layout532.json").write_text(json.dumps(layout(sys.argv[1]), indent=2))
    f = Path("observe.py")
    marker = "    bp.enabled = False"
    text = f.read_text()
    if text.count(marker) != 1:
        raise ValueError("observer drift")
    f.write_text(text.replace(marker, textwrap.indent(PROBE, "    ") + "\n" + marker))
