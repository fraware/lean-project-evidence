import ctypes, hashlib, json, random, re, sys
from pathlib import Path
root = Path(__file__).resolve().parents[2]
manifest = json.loads((root / "docs/research/ethereum-flag-artifacts-20261217.json").read_text())
p = next(p for p in manifest["profiles"] if p["cpu"] == "haswell")
raw = Path(sys.argv[1]).read_bytes()
assert raw == bytes.fromhex(p["hex"])
assert len(raw) == p["length_bytes"] == 62 and hashlib.sha256(raw).hexdigest() == p["sha256"]
here = Path(__file__).parent
asm = [x.strip() for x in (here / "flag-optimized.s").read_text().splitlines() if x.startswith("  ")]
lean = re.findall(r"\.instr ⸨instr\| (.*?) ⸩|\.instr \(\.regular \.W64 \.W64 \(\.popcnt .*?\)\)", (here / "ResearchOptimized.lean").read_text())
assert len(asm) == len(lean) == 21
assert asm == [x or "popcntq %rax, %rax" for x in lean]
assert ".instr (.regular .W64 .W64 (.popcnt (.low .rax .W64) (.low .rax .W64)))" in (here / "ResearchOptimized.lean").read_text()
valid = {x for x in range(8192) if (x >> 5).bit_count() + ((x >> 3) & 1) + ((x >> 4) & 1) == 1 and not (x & 2 and not x & 8) and not (x & 4 and x & 1)}
assert len(valid) == 33
f = ctypes.CDLL(sys.argv[2]).research_flag_optimized
f.argtypes = [ctypes.c_uint64]
f.restype = ctypes.c_uint64
rng = random.Random(20261217)
inputs = list(range(8192)) + [x | 1 << k for x in sorted(valid) for k in range(13,64)] + [rng.getrandbits(64) for _ in range(10000)]
for x in inputs:
    assert f(x) == int(x in valid), hex(x)
print("PASS: optimized exact bytes, 21 instructions, native calls", len(inputs))
