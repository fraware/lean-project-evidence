"""Audit one unmodified P5.29 native artifact. Run inside its extraction directory."""
import copy
import json
import re
import subprocess
from pathlib import Path

import review528
from review528 import digest, read, require


def decode(captures, report):
    """Match post-access PCs against linked code, independently of GDB disassembly."""
    elf = "observed529.so"
    require(digest(read(elf)) == report["binary"], "linked file digest")
    syms = subprocess.check_output(["nm", "-an", elf], text=True)
    offsets = [int(s.split()[0], 16) for s in syms.splitlines()
               if s.endswith(" __leanvm_proved_vm_verify")]
    require(len(offsets) == 1, "verifier symbol")
    bias = report["calls"][0]["pc"] - offsets[0]
    slots = [int(s.split()[0],16) + bias for s in syms.splitlines()
             if s.endswith("prepared_guest8PREPARED")]
    require(slots == [report["allocation"]["slot"]], "static symbol")
    targets = {h["pc"] - bias for c in captures for h in c["hits"]}
    instructions = {}
    pattern = re.compile(r"^\s*([0-9a-f]+):\s*([0-9a-f]{2}(?: [0-9a-f]{2})*)\s+(.+)$")
    with subprocess.Popen(["objdump", "-d", "-w", "-M", "intel", elf],
                          stdout=subprocess.PIPE, text=True) as proc:
        for line in proc.stdout:
            m = pattern.match(line)
            if not m:
                continue
            start = int(m[1], 16)
            code = bytes.fromhex(m[2])
            end = start + len(code)
            if end in targets:
                require(end not in instructions, "ambiguous access PC")
                instructions[end] = (code.hex(), " ".join(m[3].split("#")[0].split()))
        require(proc.wait() == 0, "disassembly")
    require(instructions.keys() == targets, "unresolved instruction boundary")
    for c in captures:
        for h in c["hits"]:
            code, asm = instructions[h["pc"] - bias]
            require(h["prior"].endswith(code), "loaded instruction mismatch")
            h["code"] = code
            h["asm"] = asm
    return bias

def regions(report, i):
    """Recover initialized ranges using independent caller and debugger images."""
    c = report["calls"][i]
    b = report["allocation"]
    w = c["words"]
    expected = [
        (c["ctx"], "ctx", read(f"source_ctx.{i}.bin")),
        (w[0], "proof", read(f"source_proof.{i}.bin")),
        (b["base"], "program", read("allocated")),
        (w[8], "work", bytes(w[9] * 8)),
    ]
    total = 0
    for base, name, data in sorted(expected):
        observed = read(f"{name}.{i}.bin")
        require(data and observed == data, f"snapshot {name}")
        require(0 < base and base + len(data) < 2**64, "byte range")
        total += len(data)
    require(total == 80 + w[1] + w[3]*8 + w[9]*8, "coverage")
    return total


def project(cs, report, bias):
    a = report["allocation"]
    slot = a["slot"]
    threads = [c["start"]["thread"] for c in cs]
    desc = [a["capacity"], a["base"], a["length"]]
    state = [0, 0, 0, 3]
    rank = 0
    actions = []
    summary = dict(threads=threads, slot=slot, actions=actions, stores=[])
    stamp = 0
    for i, c in enumerate(cs):
        tid = threads[i]
        entry = report["calls"][i]
        for h in [c["start"], *c["hits"], c["end"]]:
            require((h["address"], h["thread"], h["pid"]) == (slot, tid, a["pid"]),
                    "execution identity")
        require(c["start"]["words"] == state, "initial lanes")
        require(c["end"]["pc"] == entry["pc"] and
                c["end"]["regs"]["rdi"] == entry["ctx"], "machine boundary")
        for h in c["hits"]:
            stamp += 1
            r = h["regs"]
            pc = h["pc"] - bias
            lane = h["index"]
            code = h["code"]
            require(h["prior"].endswith(code), "encoding")
            if lane == 3:
                kind = "load"
                if code == "f00fb113":
                    require(i == 0 and state[3] == 3 and r["rbx"] == slot+24 and
                            r["rax"] == 3 and r["rdx"] == 1, "claim")
                    state[3] = 1
                    kind = "claim"
                elif code == "8703":
                    require(i == 0 and state == desc + [1] and r["rbx"] == slot+24 and
                            r["rax"] % 2**32 == 1, "release")
                    state[3] = 0
                    kind = "publish"
                else:
                    require(code.startswith(("448b3d", "8b05")) or code == "448b27",
                            "unclassified state access")
                    if code == "448b27":
                        addr, observed = r["rdi"], r["r12"]
                    else:
                        addr = h["pc"] + int.from_bytes(bytes.fromhex(code[-8:]), "little", signed=True)
                        observed = r["r15"] if code.startswith("44") else r["rax"]
                    require(addr == slot+24 and observed == state[3], "state read")
                actions.append(dict(stamp=stamp, thread=tid, rank=rank, op=kind,
                                    call=i, postPC=pc, code=code))
                rank += int(kind != "load")
            elif code in ("49894610", "c4c1781106"):
                require(i == 0 and state[3] == 1 and r["r14"] == slot, "store target")
                if code == "49894610":
                    require(lane == 2 and r["rax"] == a["length"], "store length")
                    state[2] = r["rax"]
                else:
                    require(lane in (0,1) and state[2] == a["length"], "descriptor pair")
                    # XMM0 was not sampled. Both destination lanes were read after the store.
                    state[:2] = desc[:2]
                    summary["slotStamp"] = stamp
                summary["stores"].append(dict(stamp=stamp, postPC=pc, code=code,
                                              words=h["words"]))
            else:
                require(state == desc + [0] and 0 <= lane < 3, "early descriptor use")
                m = re.fullmatch(r"mov (r[a-z]+),QWORD PTR \[(r[a-z]+)(?:\+(0x[0-9a-f]+))?\]", h["asm"])
                require(m and int(m[3] or "0",0) == 8*lane and r[m[1]] == desc[lane],
                        "descriptor read")
                if m[1] != m[2]:
                    require(r[m[2]] == slot, "descriptor address")
                if i == 1 and lane == 1:
                    summary.setdefault("useStamp", stamp)
            require(h["words"] == state, "lane transition")
        require(c["end"]["words"] == state == desc + [0], "completed descriptor")
        stamp += 1
    require([a["op"] for a in actions] == ["load"]*4 + ["claim","publish"] + ["load"]*4,
            "state path")
    require([a["call"] for a in actions] == [0]*7 + [1]*3, "invocation split")
    require([s["code"] for s in summary["stores"]] == ["49894610","c4c1781106"], "slot path")
    require(actions[1]["postPC"] == actions[8]["postPC"] == 0x1c3ebe
            and actions[5]["postPC"] == 0x8f73de, "fast-path load and exchange sites")
    require(summary["slotStamp"] < actions[5]["stamp"] < actions[8]["stamp"] <
            summary["useStamp"], "publication order")
    summary["afterExchange"] = cs[0]["hits"][7]["words"]
    require(summary["afterExchange"] == desc + [0], "completed exchange image")
    summary["useBase"] = cs[1]["hits"][4]["regs"]["rcx"]
    require(summary["useBase"] == desc[1], "warm pointer load")
    return summary


def main():
    review528.main()
    report = json.loads(read("replay528.json"))
    cs = [json.loads(read(f"once.{i}.json")) for i in range(2)]
    bias = decode(cs, report)
    summary = project(cs, report, bias)
    summary["bytesPerCall"] = [regions(report, i) for i in range(2)]
    count = 0
    for i, c in enumerate(cs):
        for j in range(len(c["hits"])):
            for field in ("thread", "pid", "address", "words"):
                changed = copy.deepcopy(cs)
                hit = changed[i]["hits"][j]
                if field == "words":
                    hit["words"][hit["index"]] ^= 1
                else:
                    hit[field] ^= 1
                try:
                    project(changed, report, bias)
                except ValueError:
                    count += 1
                else:
                    raise RuntimeError(("missed", i, j, field))
    for j in range(9):
        changed = copy.deepcopy(cs)
        del changed[0]["hits"][j]
        try:
            project(changed, report, bias)
        except (ValueError, KeyError):
            count += 1
        else:
            raise RuntimeError(("missed omission", j))
    summary["rejected"] = count
    summary["observations"] = [len(c["hits"]) for c in cs]
    Path("publication529.json").write_text(json.dumps(summary, indent=2) + "\n")
    print("PASS 529", count, "negative controls", summary["bytesPerCall"])


if __name__ == "__main__":
    main()
