"""Audit P5.22 archives offline with Python 3.10+ and the checked source tree."""
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from zipfile import ZipFile

from audit520 import audit, check


def inspect(log, native):
    rows = [json.loads(s[9:]) for s in log.splitlines() if s.startswith("EVENT520 ")]
    counts = Counter(r[0] for r in rows)
    check(counts[8] == counts[9] == counts[10] == 2, "wait coverage")
    current = 0
    for op, tid, src, seen, want, dst, wid, order, fail in rows:
        check(src == current, "recorder order")
        if wid:
            current += 1
        if op >= 8:
            check(op <= 10 and tid in (1,2) and not any((seen,want,dst,wid,order,fail)), "marker")
    for tid in (1,2):
        local = [r for r in rows if r[1] == tid]
        tags = [r[0] for r in local]
        check(all(tags.count(k) == 1 for k in (8,9,10)), "wait actor")
        park = tags.index(8)
        check(park and local[park-1][0] == 2 and local[park-1][5] == 5, "queue")
        check(tags[park:park+3] == [8,9,0], "resume")
        wake = tags.index(10)
        check(wake and local[wake-1][0] == 3 and local[wake-1][3] == 5, "wake")
    filtered = "\n".join(s for s in log.splitlines() if not s.startswith("EVENT520 ")
                           or json.loads(s[9:])[0] < 8)
    audit(filtered,native)
    return counts


def verify(root):
    here = Path(__file__).parent
    data = json.loads((here / "P522-evidence.json").read_text())
    for name, item in data["archives"].items():
        check(hashlib.sha256((root/(name+".zip")).read_bytes()).hexdigest() == item["sha256"], name)
    totals = Counter()
    with ZipFile(root/"p522-retry.zip") as r, ZipFile(root/"p522-contract.zip") as c, \
         ZipFile(root/"p522-explore.zip") as e, tempfile.TemporaryDirectory() as tmp:
        names = [x for x in r.namelist() if re.fullmatch(r"(native|tree|stacked)-\d+\.log",x)]
        check(len(names)==16, "capture count")
        for name in names:
            log = r.read(name)
            totals.update(inspect(log.decode(), name.startswith("native")))
            (Path(tmp)/name).write_bytes(log)
        src = subprocess.check_output([sys.executable, here/"quote522.py",tmp])
        check(src == c.read("Captured522.lean"), "quotation")
        check(r.read("Table520.lean") == c.read("Table520.lean") == e.read("table.txt"), "table")
        for stem in ("Caller522","Thread522","Graph521"):
            check(c.read(stem+".lean") == (here/(stem+".lean")).read_bytes(),stem)
        audited = 0
        for stem in ("Caller522","Thread522","Captured522"):
            ns = re.findall(r"^theorem (\w+)",c.read(stem+".lean").decode(),re.M)
            log = c.read(stem+".log").decode()
            check(ns and len(set(ns))==len(ns) and "sorryAx" not in log, stem)
            for n in ns:
                hits = re.findall(rf"'P522\.{n}'\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)",log)
                check(len(hits)==1 and set(filter(None,map(str.strip,hits[0].split(",")))) <=
                      {"propext","Classical.choice","Quot.sound"},n)
            audited += len(ns)
        for mode in ("debug","fast"):
            paths = e.read(mode+".txt").splitlines()
            check(len(set(paths)) == len(paths) == data["paths"][mode],mode)
        print("checked",audited,"axiom reports,",sum(totals.values()),"events",dict(sorted(totals.items())))


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
