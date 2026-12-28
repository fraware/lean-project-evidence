"""Replay P530 region writes against the archived P529 debugger images.

Run inside the verified native archive after review529.py. The initialized
ranges have disjoint addresses. A separate bytearray per base models only
the initialized prefix and never reads spare vector capacity.
"""
import json
import struct
from itertools import permutations
from pathlib import Path


def require(ok, label):
    if not ok:
        raise ValueError(label)


def execute(regions, schedule):
    # Missing regions stay absent, including an omitted all-zero scratch area.
    image = {}
    for name in schedule:
        addr, source, _ = regions[name]
        buf = image.setdefault(addr, bytearray())
        if not buf:
            buf.extend(source)
        else:
            require(len(source) == len(buf), "extent changed")
            buf[:] = source
    return image


def matches(regions, image):
    return len(image) == len(regions) and all(
        image.get(base) == expected for base, _, expected in regions.values()
    )


def replay(i, wire, report):
    call = report["calls"][i]
    alloc = report["allocation"]
    require(wire[2:4] == [alloc["base"], alloc["length"]], "descriptor")
    require(wire[9] == 100196, "scratch extent")
    program = Path("allocated").read_bytes()
    proof = Path(f"source_proof.{i}.bin").read_bytes()
    require(len(program) == wire[3] * 8 and len(proof) == wire[1], "source extents")
    # Encode header directly from the logged Rust fields, independently of
    # the caller's serialized header and the GDB header.
    regions = {
        "program": (wire[2], program),
        "proof": (wire[0], proof),
        "work": (wire[8], bytes(8 * wire[9])),
        "ctx": (call["ctx"], struct.pack("<10Q", *wire)),
    }
    regions = {name: (p, src, Path(f"{name}.{i}.bin").read_bytes())
               for name, (p, src) in regions.items()}
    end = 0
    for p, src, _ in sorted(regions.values(), key=lambda r: r[0]):
        require(end <= p and p > 0 and p + len(src) < 2**64, "overlap or wrap")
        end = p + len(src)
    total = sum(len(src) for _, src, _ in regions.values())
    require(total == 9_163_168, "coverage")
    passed = rejected = 0
    for order in permutations(regions):
        for schedule in (order, order + order[::-1]):
            require(matches(regions, execute(regions, schedule)), "incorrect image")
            passed += 1
    for name, (base, src, _) in regions.items():
        remaining = [n for n in regions if n != name]
        require(not matches(regions, execute(regions, remaining)), "undetected omission")
        rejected += 1
        for offset in (0, len(src)//2, len(src)-1):
            image = execute(regions, regions)
            image[base][offset] ^= 1
            require(not matches(regions, image), "undetected late write")
            rejected += 1
    print(f"PASS 530 entry {i} initialized={total} schedules={passed} rejected={rejected}")


if __name__ == "__main__":
    report = json.loads(Path("replay528.json").read_bytes())
    wires = [json.loads(line.removeprefix("WIRE516 ")) for line in
             Path("trace.log").read_text().splitlines() if line.startswith("WIRE516 ")]
    require(len(wires) == 2, "expected two invocations")
    for index, words in enumerate(wires):
        replay(index, words, report)
