"""Independent, fixture-specific replay. Python 3.10+ and three unmodified CI zips."""
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import sys
import zipfile


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def replay(events, exact=True):
    writes = [3]
    owner = filled = None
    consumers = []
    last = {}
    alternatives = []
    releases = []
    for i, (op, tid, src, seen, want, dst, wid, order, fail) in enumerate(events):
        check(tid in (1, 2, 3) and op in range(8), "actor or opcode")
        if exact:
            check(src == len(writes) - 1, "source occurrence")
        if op in (0, 1, 2, 3, 7):
            check(0 <= src < len(writes) and writes[src] == seen == writes[-1], "value")
            alternatives.extend((i, j) for j in range(len(writes)-1) if writes[j] == seen)
        else:
            check(not any((seen, want, dst, wid, order, fail)), "marker")
        prior = last.get(tid)
        if op == 0:
            check((order, fail, want, dst) == (1, 0, 0, 0) and tid != owner, "load")
        elif op in (1, 2):
            check(prior and prior[0] in (0, 1) and prior[1] == want, "compare operand")
            check(tid != owner and fail == 1, "CAS actor")
            check((want in (2, 3) and (dst, order) == (1, 1)) or
                  (want, dst, order) == (1, 5, 0), "CAS operation")
            if op == 2:
                check(want == seen, "CAS success")
                if dst == 1:
                    check(owner is None, "duplicate owner")
                    owner = tid
                else:
                    check(owner is not None, "orphan queue")
        elif op in (3, 7):
            check(owner == tid and seen in (1, 5) and (order, fail, want) == (2, 0, 0), "swap")
            check((dst == 2 and filled is None) or
                  (op == 3 and dst == 0 and filled == owner), "invalid release")
            releases.append((op, tid, dst))
            owner = None
        elif op == 4:
            check(owner == tid and filled is None, "slot overwrite")
            filled = tid
        elif op == 5:
            check(writes[-1] == 0 and prior in ((0, 0), (1, 0), (3, 0)), "use")
            consumers.append(tid)
        else:
            check(tid != owner, "reentry")
        last[tid] = (op, dst if op == 3 else seen)
        if op in (2, 3, 7):
            check(wid == len(writes), "write ordinal")
            writes.append(dst)
        else:
            check(wid == 0, "fabricated write")
    check(writes == [3, 1, 2, 1, 2, 1, 5, 2, 1, 5, 0], "history")
    check(releases == [(3,1,2), (7,1,2), (3,1,2), (3,2,0)], "attempts")
    check(filled == 2 and sorted(consumers) == [1,2,3], "publication")
    return alternatives


def audit(log, native):
    events = [json.loads(s[9:]) for s in log.splitlines() if s.startswith("EVENT520 ")]
    alternatives = replay(events)
    for i, old in alternatives:
        changed = events.copy()
        changed[i] = events[i].copy()
        changed[i][2] = old
        replay(changed, exact=False)
        try:
            replay(changed)
        except ValueError as exc:
            check(str(exc) == "source occurrence", "unrelated rejection")
        else:
            raise ValueError("alias accepted")
    def fields(tag, splits):
        return [s.split(" ", splits)[1:] for s in log.splitlines() if s.startswith(tag+"520 ")]
    first, final = fields("CREATE", 6)
    discard, = fields("DISCARD", 2)
    data, = fields("DATA", 2)
    code, words = json.loads("[" + data[1].replace("] [", "], [") + "]")
    check(len(code) == 19 and len(words) == 49, "fixture")
    check(first[0] == "1" and discard == first[1:3] and final[0] == "2", "origin")
    check(json.loads(first[-1]) == json.loads(final[-1]) == words, "content")
    _, gen, base, size, cap, _ = final
    check((0 < int(first[1]) < int(gen)) if native else first[1] == gen == "0", "generation")
    check(int(size) == len(words) <= int(cap), "capacity")
    loans = fields("BORROW", 5)
    check(sorted(loans) == [[t, gen, base, size, cap] for t in "123"], "borrow")
    frames = fields("FRAME", 4)
    check(sorted(t[0] for t in frames) == list("123") and len({t[1] for t in frames}) == 1, "frame")
    for tid, obj, ctx, raw in frames:
        h = json.loads(raw)
        check(h == [h[0],3,int(base),len(words),0,0,0,0,h[8],8], "wire")
        regions = [(int(ctx),80),(h[0],3),(int(base),8*int(cap)),(h[8],64)]
        for idx,(p,n) in enumerate(sorted(regions)):
            check(0 < p and p+n <= 2**64, "address")
            if idx:
                check(end <= p, "overlap")
            end = p+n
    check(f"PASS 520 retry unwind queue publication and teardown {gen} {base}" in log, "drop")
    return len(events), sum(e[0] == 1 for e in events), len(alternatives)


def traces(z):
    names = [f"native-{i}.log" for i in range(1,11)]
    names += [f"{k}-{i}.log" for k in ("stacked","tree") for i in range(3)]
    totals = [audit(z.read(n).decode(), n.startswith("native")) for n in names]
    print("logs, events, failed CAS, rejected equal-valued substitutions:", len(names), *map(sum,zip(*totals)))


def main(root):
    here = Path(__file__).resolve().parent
    data = json.loads((here / "P520-evidence.json").read_text())
    archives = {}
    for entry in data["artifacts"]:
        path = root / (entry["name"] + ".zip")
        with path.open("rb") as f:
            digest = hashlib.sha256()
            for chunk in iter(lambda: f.read(1 << 20), b""):
                digest.update(chunk)
        check(digest.hexdigest() == entry["sha256"], path)
        archives[entry["name"]] = path
    with zipfile.ZipFile(archives["p520-retry"]) as r, \
         zipfile.ZipFile(archives["p520-contract"]) as c, \
         tempfile.TemporaryDirectory() as tmp:
        traces(r)
        check(c.read("Table520.lean") == r.read("Table520.lean"), "operation table")
        for name in r.namelist():
            if re.fullmatch(r"(native|stacked|tree)-[0-9]+\.log", name):
                (Path(tmp) / name).write_bytes(r.read(name))
        src = subprocess.check_output([sys.executable, here / "quote520.py", tmp])
        check(src == c.read("Captured520.lean"), "generated proof source")
        names = re.findall(r"^theorem (\w+)", src.decode(), re.M)
        for stem in ("Retry520","Caller520"):
            names += re.findall(r"^theorem (\w+)", (here / (stem + ".lean")).read_text(), re.M)
        logs = "\n".join(c.read(k + ".log").decode() for k in ("Retry520","Caller520","Captured520"))
        check(len(names) == len(set(names)) and "sorryAx" not in logs, "reports")
        for n in names:
            hits = re.findall(rf"'P520\.{n}'\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)", logs)
            check(len(hits) == 1 and set(filter(None, map(str.strip, hits[0].split(",")))) <=
                  {"propext","Classical.choice","Quot.sound"}, n)
        print("reproduced quotation and checked axiom reports:", len(names))
    with zipfile.ZipFile(archives["p520-observed"]) as z:
        trace = z.read("trace.log").decode()
        paths = re.findall(r"^TRACE(?:520 (unwind empty)|510 cache ([01]) )", trace, re.M)
        check(paths == [("unwind empty",""), ("","0"), ("","1")], "cold/warm")
        check(trace.count("PASS 512 read-only full allocation at entry and return") == 2, "pages")
        check(z.read("p4-elf-sha256.txt").decode().split()[0] == data["elf_sha256"], "binary record")
        seal, = re.findall(r"^TRACE512 seal (\d+) (0x[0-9a-f]+) (\d+)$", trace, re.M)
        work = re.findall(r"^TRACE518 work (\d+) (0x[0-9a-f]+)$", trace, re.M)
        check(len(work) == 2 and len(set(t for t, _ in work)) == 2, "scratch generations")
        check([t for t, _ in work] == re.findall(r"^TRACE518 retained (\d+)$", trace, re.M), "return")
        for i, (_, addr) in enumerate(work):
            record = json.loads(z.read(f"entry.{i}.json"))
            check(record["linked_library_sha256"] == data["elf_sha256"], "library")
            check(record["verdict"] == 1 and record["assembly_entry_reached"], "entry")
            check(record["input_buffers_unchanged"] and record["callee_saved_preserved"]
                  and record["direction_flag_preserved"], "return state")
            check(record["entry_program_sha256"] == record["expected_program_sha256"]
                  == data["program_sha256"], "guest")
            h = record["context_words"]
            check(h[2] == int(seal[1],16) and h[3] <= int(seal[2])
                  and 8*h[3] == record["entry_program_bytes"] == 8171680, "storage")
            check(h[8] == int(addr,16) and h[9] == record["work_words"], "work")
        check(b"instruction mismatch" in z.read("p4-elf-mutation-check.log"), "mutation")
        print("matched linked unwind, cold and warm cache, and read-only checks")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
