#!/usr/bin/env python3
"""Generate independently labelled negative controls for the fixed ELF checker.
All changes are to disposable copies, never the successful evidence artifact.
"""
from pathlib import Path
import struct
import sys
import subprocess

source, dest = map(Path, sys.argv[1:])
dest.mkdir(parents=True, exist_ok=False)
raw = source.read_bytes()
assert raw[:6] == b"\x7fELF\x02\x01"
addr, size = next((int(r[0], 16), int(r[1], 16)) for r in
    (line.split() for line in subprocess.check_output(
        ["nm", "-S", "--defined-only", str(source)], text=True).splitlines())
    if len(r) == 4 and r[3] == "research_flag")
assert (addr, size) == (4096, 147)
phoff = struct.unpack_from("<Q", raw, 32)[0]
phentsize, phnum = struct.unpack_from("<HH", raw, 54)
phs = [(phoff + i*phentsize, struct.unpack_from("<IIQQQQQQ", raw, phoff+i*phentsize)) for i in range(phnum)]
[(phpos, ph)] = [(pos, ph) for pos, ph in phs if ph[0] == 1 and ph[3] <= addr and addr+size <= ph[3]+ph[5]]
off = ph[2] + addr - ph[3]
assert raw[off:off+3] == bytes.fromhex("4889f8")
def emit(name, data):
    (dest / name).write_bytes(data)

emit("accept.original", raw)
# A non-code, non-loaded section-name table byte is not necessarily relevant
# to the function certificate, so it is intentionally excluded.
for index in range(size):
    for bit in range(8):
        changed = bytearray(raw)
        changed[off+index] ^= 1 << bit
        emit(f"byte.{index:03d}.{bit}", changed)
# Alter actual symbol metadata, not merely the content bytes.
shoff = struct.unpack_from("<Q", raw, 40)[0]
shentsize, shnum = struct.unpack_from("<HH", raw, 58)
sections = [struct.unpack_from("<IIQQQQIIQQ", raw, shoff+i*shentsize) for i in range(shnum)]
symtabs = [s for s in sections if s[1] == 2]
assert len(symtabs) == 1
symtab = symtabs[0]
strings = sections[symtab[6]]
hits = []
for pos in range(symtab[4], symtab[4]+symtab[5], symtab[9]):
    name = struct.unpack_from("<I", raw, pos)[0]
    value, length = struct.unpack_from("<QQ", raw, pos+8)
    nameoff = strings[4]+name
    if raw[nameoff:raw.index(b"\0",nameoff)] == b"research_flag":
        assert (value,length) == (addr,size)
        hits.append(pos)
assert len(hits) == 1
for n in (1, 146, 148, 256):
    changed = bytearray(raw)
    struct.pack_into("<Q", changed, hits[0]+16, n)
    emit(f"extent.{n}", changed)
for flags in (4, 7):
    changed = bytearray(raw)
    struct.pack_into("<I", changed, phpos+4, flags)
    emit(f"permissions.{flags}", changed)
changed = bytearray(raw)
struct.pack_into("<H", changed, 18, 183)
emit("architecture.arm", changed)
changed = bytearray(raw)
struct.pack_into("<H", changed, 16, 2)
emit("type.exec", changed)
# Truncate the actual ELF at each byte of the function.
for n in range(size):
    emit(f"truncation.{n:03d}", raw[:off+n])
print("Generated 1 valid and", size*8+4+2+2+size, "invalid ELF controls")
