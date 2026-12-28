"""Independent replay for the controlled P5.27 schedules.

Usage: python3 review527.py PUBLICATION_DIR ENTRY_DIR
This checks the recorded schedule, not general weak-memory consistency.
"""
from pathlib import Path
import copy
import json
import re
import sys


def require(ok, label):
    if not ok:
        raise ValueError(label)


def one(indices, label):
    indices = list(indices)
    require(len(indices) == 1, label)
    return indices[0]


def validate(rows):
    version, word = 0, 3
    for j, row in enumerate(rows):
        require(len(row) == 9 and all(type(n) is int and n >= 0 for n in row), "row")
        op, tid, src, seen, old, dst, stamp, order, fail = row
        require(src == version and tid in (7, 19), "stamp or tid")
        if op in (0, 1, 2, 3, 7):
            require(seen == word, "serialized read")
        if op in (2, 3, 7):
            version += 1
            require(stamp == version, "write ID")
            if op == 2:
                require(seen == old and (old, dst) in {(3, 1), (2, 1), (1, 5)}, "CAS")
                require((order, fail) == (int(dst == 1), 1), "CAS order")
            else:
                require(order == 2 and dst in (0, 2), "release")
            word = dst
        else:
            require(stamp == 0, "nonwrite")
            if op == 0:
                require(order == 1, "acquire")
    fill = one((i for i, r in enumerate(rows) if r[0] == 4), "fill")
    release = one((i for i, r in enumerate(rows) if r[0] == 3 and r[5] == 0), "publication")
    use = one((i for i, r in enumerate(rows) if r[0] == 5), "use")
    claim = max(i for i, r in enumerate(rows[:fill]) if r[1] == rows[fill][1])
    require(rows[claim][0] == 2 and rows[claim][5] == 1, "owner")
    require(rows[fill][1] == rows[release][1] == 7 and rows[use][1] == 19, "owner/reader")
    require([r[0] for r in rows[:claim] if r[0] in (3, 7)] == [3, 7], "retry")
    queue = one((i for i, r in enumerate(rows) if r[0] == 2 and r[5] == 5), "queue")
    selected = max(i for i, r in enumerate(rows[:use]) if r[1] == 19 and r[0] == 0)
    require(claim < fill < queue < release < selected < use, "time")
    require(rows[selected][2] == rows[release][6] == rows[use][2], "reads-from")
    require(rows[selected][3] == 0, "complete")
    return claim, fill, queue, release, selected, use


def replay(root, mode):
    rows = [json.loads(x) for x in (root / (mode + ".rows")).read_text().splitlines()]
    claim, fill, queue, release, selected, use = validate(rows)
    descriptor = (root / (mode + ".descriptor")).read_text()
    require(descriptor.startswith(f"fill={fill} words=1021460 ") and
            "same_slot=true same_base=true copy_rejected=true" in descriptor, "payload")
    lean = (root / "Captured527.lean").read_text()
    case = lean.split(f"def {mode}Use : Row := ")[1].split(f"theorem {mode}Accepted")[0]
    quoted = [list(map(int, x.split(","))) for x in re.findall(r"⟨([0-9,]+)⟩", case)]
    require(quoted == rows[:use+1][::-1], "Lean inputs")
    faults = [(fill, 1, 19), (release, 7, 0), (selected, 7, 0),
              (selected, 2, 2), (use, 2, 1), (use, 1, 7), (queue, 6, 1)]
    for i, col, val in faults:
        mutant = copy.deepcopy(rows)
        mutant[i][col] = val
        try:
            validate(mutant)
        except ValueError:
            continue
        raise AssertionError((i, col, val))
    print(mode, "claim fill queue release acquire use", claim, fill, queue,
          release, selected, use, "mutations rejected", len(faults))


def axioms(root, name):
    log = (root / (name + ".log")).read_text()
    src = (root / (name + ".lean")).read_text()
    decls = re.findall(r"^theorem (\w+)", src, re.M)
    require(decls and "sorryAx" not in log and "error:" not in log, name)
    for decl in decls:
        matches = re.findall(rf"'P527\.(?:\w+\.)?{decl}'\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)", log)
        require(len(matches) == 1 and not (set(matches[0].replace(" ", "").split(",")) -
                {"", "propext", "Quot.sound", "Classical.choice"}), decl)
    print(name, len(decls))
    return len(decls)


if __name__ == "__main__":
    publication, entry = map(Path, sys.argv[1:])
    for name in ("fast", "debug"):
        replay(publication, name)
    total = 0
    for name in ("Publication527", "Cases527"):
        require((publication / (name + ".lean")).read_bytes() ==
                (entry / (name + ".lean")).read_bytes(), name)
        require(axioms(publication, name) == axioms(entry, name), "counts")
        total += len(re.findall(r"^theorem ", (entry / (name + ".lean")).read_text(), re.M))
    total += axioms(publication, "Claim527Proof") + axioms(publication, "Captured527")
    total += axioms(entry, "Entry527")
    print("PASS", total, "distinct P527 declarations")
