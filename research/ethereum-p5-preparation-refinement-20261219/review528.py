"""Replay P5.28 native evidence in a directory extracted from p528-native.zip."""
import copy
import hashlib
import json
import struct
from pathlib import Path


def require(condition, label):
    if not condition:
        raise ValueError(label)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def read(name):
    return Path(name).read_bytes()


def records(lines, tag):
    return [[stage, *[int(n, 0) for n in values]]
            for line in lines if line.startswith(tag + " ")
            for _, stage, *values in [line.split()]]


def lifecycle(rows, events, generations):
    require([r[0] for r in rows] == [
        "callback", "cold", "enter", "entry", "return", "leave",
        "warm", "enter", "entry", "return", "leave"], "event sequence")
    _, pid, ticket, base, size, capacity, temporary = rows[0]
    slot = rows[1][-1]
    require(pid > 0 and ticket > 0 and temporary > 0 and slot > 0, "identity")
    require(base > 0 and base % 4096 == 0 and 0 < size <= capacity, "layout")
    require(generations == [[s, ticket, base, capacity] for s in
                            ("seal", "enter", "leave", "enter", "leave")], "generation")
    require(events[0][3:] == [base, size, capacity], "allocation")
    for j in range(2):
        stage = "cold" if j == 0 else "warm"
        k = 1 + j * 5
        for offset in (0, 1, 4):
            require(rows[k + offset][1:] == [pid, ticket, base, size, capacity, slot],
                    "descriptor")
        require(events[1 + 2*j] == ["cache", j, events[0][1], events[0][1],
                                    events[0][2], slot], stage)
        require(events[2 + 2*j] == ["use", slot, base, size], "borrow")
        ctx = json.loads(read(f"entry.{j}.json"))["context_address"]
        require(rows[k+2:k+4] == [["entry", pid, j, ctx], ["return", pid, j, ctx]],
                "machine boundary")
    return dict(pid=pid, ticket=ticket, base=base, length=size, capacity=capacity, slot=slot)


def geometry(ctx, words, cap):
    p, n, base, length, *_, work, count = words
    require(ctx and ctx % 8 == 0 and 0 < length <= cap and count == 100196, "context")
    areas = sorted([(ctx, 80), (p, n), (base, 8*cap), (work, 8*count)])
    end = 0
    for start, size in areas:
        require(start >= end and start > 0 and size > 0 and start + size < 2**64, "ranges")
        end = start + size


def check_load(hit, entry):
    index = hit["index"]
    delta, suffix, register = {
        3: (8, "488b7718", "rsi"),
        2: (57, "488b4710", "rax"),
    }[index]
    require(hit["delta"] == delta and hit["pc"] == entry["entry_pc"] + delta,
            "instruction address")
    require(hit["before"].endswith(suffix), "unexpected MOV encoding")
    require(hit["regs"]["rdi"] == entry["context_address"], "context register")
    require(hit["regs"][register] == entry["context_words"][index], "load result")


def main():
    lines = Path("trace.log").read_text().splitlines()
    rows = [r for line in lines for tag in ("EVENT528", "GDB528")
            for r in records([line], tag)]
    events = records(lines, "TRACE510")
    gens = records(lines, "TRACE512")
    identity = lifecycle(rows, events, gens)
    mutations = 0
    for i, row in enumerate(rows):
        for j in range(len(row)):
            if (i,j) == (0,6):  # temporary object address is intentionally unconstrained
                continue
            altered = [r.copy() for r in rows]
            altered[i][j] = "unknown" if j == 0 else row[j] ^ 8
            try:
                lifecycle(altered, events, gens)
            except ValueError:
                mutations += 1
            else:
                raise RuntimeError((i, j))
    allocated = read("allocated")
    require(digest(allocated) == "d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203",
            "canonical fixture")
    binary = Path("p4-elf-sha256.txt").read_text().split()[0]
    calls = []
    for i in range(2):
        entry = json.loads(read(f"entry.{i}.json"))
        ctx = entry["context_address"]
        words = entry["context_words"]
        geometry(ctx, words, identity["capacity"])
        require(words[2:4] == [identity["base"], identity["length"]], "program")
        require(entry["linked_library_sha256"] == binary and entry["verdict"] == 1, "binary")
        images = {k: read(f"{k}.{i}.bin") for k in ("ctx", "proof", "program", "work")}
        require(images["ctx"] == read(f"source_ctx.{i}.bin") == struct.pack("<10Q", *words),
                "typed context")
        require(images["proof"] == read(f"source_proof.{i}.bin")
                and len(images["proof"]) == words[1], "proof")
        require(images["program"] == allocated and len(allocated) == 8*words[3], "vector")
        require(images["work"] == bytes(words[9]*8), "scratch")
        loads = json.loads(read(f"loads.{i}.json"))
        require(sorted(h["index"] for h in loads) == [2,3], "load coverage")
        require([h["index"] for h in loads] == [3,2], "read order")
        for h in loads:
            check_load(h, entry)
            for key in ("delta", "pc", "before", "rdi", "rax" if h["index"] == 2 else "rsi"):
                changed = copy.deepcopy(h)
                if key == "before":
                    changed[key] = "00"*15
                elif key in changed:
                    changed[key] ^= 8
                else:
                    changed["regs"][key] ^= 8
                try:
                    check_load(changed, entry)
                except ValueError:
                    mutations += 1
                else:
                    raise RuntimeError(("missed load edit", i, key))
        calls.append(dict(ctx=ctx, words=words, pc=entry["entry_pc"],
                          images={k:digest(v) for k,v in images.items()}, loads=loads))
    result = dict(allocation=identity, binary=binary, rejected=mutations, calls=calls)
    Path("replay528.json").write_text(json.dumps(result, indent=2) + "\n")
    print("PASS 528", identity, "rejected", mutations)


if __name__ == "__main__":
    main()
