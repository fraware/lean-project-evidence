"""Offline P5.32 witness cross-check. Python 3.11+, libnettle 8, binutils."""
from pathlib import Path
import ctypes
import functools
import hashlib
import json
import re
import struct
import subprocess
import sys


def require(ok, label):
    if not ok:
        raise ValueError(label)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def keccak(data):
    """Legacy Keccak-256 padding, using Nettle's Keccak-f permutation."""
    require(sys.byteorder == "little", "host endianness")
    permute = ctypes.CDLL("libnettle.so.8").nettle_sha3_permute
    permute.argtypes = [ctypes.POINTER(ctypes.c_uint64)]
    permute.restype = None
    state = (ctypes.c_uint64 * 25)()
    padded = bytearray(data)
    padded.append(1)
    padded.extend(bytes(-len(padded) % 136))
    padded[-1] |= 128
    for pos in range(0, len(padded), 136):
        for j, x in enumerate(struct.unpack_from("<17Q", padded, pos)):
            state[j] ^= x
        permute(state)
    return bytes(state)[:32]


def prepare(guest):
    require(len(guest) % 8 == 0, "guest size")
    require(keccak(b"").hex() == "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470", "Keccak")
    words = memoryview(guest).cast("Q")
    out = bytearray(keccak(b"leanvm-v1" + guest))
    out.extend(struct.pack("<Q", len(words)))
    for start in range(0, len(words), 8192):
        groups = {}
        for j, x in enumerate(words[start:start+8192]):
            if x:
                groups.setdefault(x, []).append(j)
        out.extend(struct.pack("<Q", len(groups)))
        for x in sorted(groups, key=lambda x: (len(groups[x]), x)):
            js = groups[x]
            out.extend(struct.pack("<QQ", x, len(js)))
            out.extend(struct.pack(f"<{len(js)}H", *js))
            out.extend(bytes(-len(out) % 8))
    return bytes(out)


def relocations(path):
    report = subprocess.check_output(["readelf", "-rW", path], text=True)
    return {int(a, 16): int(b, 16) for a, b in re.findall(
        r"^([0-9a-f]+)\s+\S+\s+R_X86_64_RELATIVE\s+([0-9a-f]+)\s*$", report, re.M)}


def verify(root):
    @functools.cache
    def read(name):
        return (root / name).read_bytes()

    guest = read("guest")
    require(digest(guest) == "11b60dc963d683ceeb15a1182d2088aa1f446f3f9cd4919f3583da8e4938e796", "guest")
    canonical = prepare(guest)
    require(canonical == read("allocated"), "initial storage")
    elf = read("observed529.so")
    require(digest(elf) == "355f23c5206c596296ab6009e49b050c5a35c5abbac6228f3f5c41f637214a36", "ELF")
    rel = relocations(root / "observed529.so")
    layout = json.loads(read("layout532.json"))
    trace = read("trace.log").decode().splitlines()
    events = [line.split()[1:] for line in trace if line.startswith("TRACE512 ")]
    require([e[0] for e in events] == ["seal","enter","leave","enter","leave"], "event order")
    gen, addr, cap = [int(x, 0) for x in events[0][1:]]
    require(0 < gen <= 256 and cap*8 == 9207808 and addr % 4096 == 0, "generation")
    require(all(e[2:] == events[0][2:] for e in events), "allocation drift")
    uses = [[int(v,0) for v in line.split()[2:]] for line in trace if line.startswith("TRACE510 use ")]
    require(len(uses) == 2, "cache count")
    work = [int(line.split()[3], 0) for line in trace if line.startswith("TRACE518 work ")]
    require(len(work) == 2 and work[0] != work[1], "work identity")
    records = [{k: json.loads(read(f"{k}.{i}.json")) for k in ("platform532","entry","once","loads")}
               for i in range(2)]

    def check(i, rec, reloc, payload, generation):
        p, entry, o, loads = (rec[k] for k in ("platform532","entry","once","loads"))
        bias = p["bias"]
        va, off, size = layout["sections"][".text"]
        require(digest(elf[off:off+size]) == p["sections"][".text"], "text")
        require(generation == gen == int(events[2*i+2][1]), "generation")
        require(uses[i] == [o["end"]["address"],addr,len(payload)//8], "cache reference")
        require(entry["linked_library_sha256"] == digest(elf) == p["sha256"], "library")
        require(payload == canonical and digest(payload) == entry["entry_program_sha256"], "program")
        ctx = list(struct.unpack("<10Q", read(f"ctx.{i}.bin")))
        require(ctx == p["words"] == entry["context_words"], "context")
        require(ctx[2:4] == [addr,len(payload)//8] and ctx[8] == work[i], "descriptor")
        require(ctx[1] == len(read(f"proof.{i}.bin")) and ctx[9]*8 == len(read(f"work.{i}.bin")), "lengths")
        require(p["rdi"] == entry["context_address"] == o["end"]["regs"]["rdi"], "rdi")
        require(p["pc"] == o["end"]["pc"] == entry["entry_pc"] == bias+layout["entry"], "entry")
        require(p["ret"] == entry["return_pc"] and entry["verdict"] == 1, "return")
        def text_at(pc, n):
            j = pc - bias - va
            require(0 <= j <= size-n, "text bounds")
            return elf[off+j:off+j+n]

        call = text_at(p["ret"]-6, 6)
        require(call[:2] == b"\xff\x15", "indirect call")
        slot = p["ret"] - bias + struct.unpack("<i",call[2:])[0]
        require(bias+reloc[slot] == p["pc"], "call relocation")
        for helper in ("memcpy","memset"):
            slot = p["areas"][helper][0] - bias
            require(bias+reloc[slot] == p["targets"][helper] ==
                    int.from_bytes(bytes.fromhex(p["gotBytes"][helper]),"little"), "helper")
        states = []
        for hit in [o["start"], *o["hits"], o["end"]]:
            require((hit["pid"],hit["thread"],hit["address"]) ==
                    (p["pid"],p["thread"],o["end"]["address"]), "occurrence")
            require(text_at(hit["pc"]-15,15).hex() == hit["prior"], "instruction window")
            if not states or hit["words"] != states[-1]:
                states.append(hit["words"])
        full = [cap,addr,len(payload)//8,0]
        require(states == ([[0,0,0,3],[0,0,0,1],[0,0,full[2],1],full[:3]+[1],full]
                           if i == 0 else [full]), "publication")
        require([v["index"] for v in loads] == [3,2], "load order")
        for v, reg in zip(loads, ["rsi","rax"], strict=True):
            require(v["pc"] == p["pc"] + v["delta"] and v["regs"][reg] == ctx[v["index"]]
                    and text_at(v["pc"]-15,15).hex() == v["before"], "load")
        return len(o["hits"])+2+len(loads)

    require(records[0]["once"]["end"]["address"] == records[1]["once"]["start"]["address"]
            and records[0]["platform532"]["pid"] == records[1]["platform532"]["pid"]
            and records[0]["platform532"]["thread"] != records[1]["platform532"]["thread"], "session")
    count = sum(check(i, rec, rel, read(f"program.{i}.bin"), int(events[2*i+1][1])) for i,rec in enumerate(records))
    import copy
    edits = []
    for field in ("once", "platform532", "entry"):
        edits.append((dict(records[0], **{field:records[1][field]}),rel,canonical,gen))
    bad = copy.deepcopy(records[0])
    bad["once"]["hits"][6]["words"][3] = 0
    edits.append((bad,rel,canonical,gen))
    bad = copy.deepcopy(records[0])
    bad["loads"][1]["before"] = "00"*15
    edits.append((bad,rel,canonical,gen))
    edits.extend([(records[0],rel | {0x962140:0x246c80},canonical,gen),
                  (records[0],rel,canonical[:-1]+bytes([canonical[-1]^1]),gen),
                  (records[0],rel,canonical,gen+1)])
    for j,args in enumerate(edits):
        try:
            check(0,*args)
        except ValueError as exc:
            print("rejected",j,str(exc))
        else:
            raise RuntimeError(f"accepted edit {j}")
    print("PASS 535",count,"windows",len(edits),"controls",digest(canonical))


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
