"""Reproduce the P5.23 evidence checks from the two original CI archives."""
from collections import Counter
import hashlib
from itertools import product
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
from zipfile import ZipFile

HERE = Path(__file__).resolve().parent


def check(ok, label):
    if not ok:
        raise ValueError(label)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def recover(path):
    histories, runs = [], {}
    with ZipFile(path) as z:
        for name in sorted(z.namelist()):
            if name.endswith(".log"):
                rows = [json.loads(s[9:]) for s in z.read(name).decode().splitlines()
                        if s.startswith("EVENT520 ")]
                if rows not in histories:
                    histories.append(rows)
                runs[name] = histories.index(rows)
    return dict(histories=histories, runs=runs)


def expected(debug):
    """Independent enumeration by operation, ignoring MIR block numbering."""
    states = [0,1,2,3,5]
    def marker(op):
        return (op,0,0,0,0,0)
    def load(x):
        return (0,x,0,0,1,0)
    end = (load(0),marker(5)) if debug else (marker(5),)
    for a,b,c in product(states,repeat=3):
        start = (marker(6),load(a))
        if a == 0:
            yield 6,7,start+end
        elif b == 0:
            yield 6,8,start+(load(b),)+end
        else:
            yield 6,c,start+(load(b),load(c))
    yield 0,9,end
    for v in states:
        for w in (1,2,3):
            yield w,v,((1,v,w,5 if w==1 else 1,int(w!=1),1),)
        wait = (marker(8),marker(9),load(v))
        yield 1,v,((2,1,1,5,0,1),)+wait
        yield 5,v,wait
    for w,old in product((2,3),(1,5)):
        claim = ((2,w,w,1,1,1),)
        wake = (marker(10),) if old==5 else ()
        yield w,10,claim+(marker(4),(3,old,0,0,2,0))+wake+end
        yield w,11,claim+((3,old,0,2,2,0),)+wake
        yield w,12,claim+((7,old,0,2,2,0),)+wake


def audit(archive, previous):
    manifest = json.loads((HERE/"P523-evidence.json").read_text())
    check(sha(archive)==manifest["archive"]["sha256"], "control archive")
    if previous:
        check(sha(previous)==manifest["prior"]["sha256"], "input archive")
        check(recover(previous)==json.loads((HERE/"traces523.json").read_text()), "input rows")
    with ZipFile(archive) as z, tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        out = base/"evidence"
        out.mkdir()
        for name,digest in manifest["members"].items():
            check(Path(name).name==name, "member path")
            p = out/name
            p.write_bytes(z.read(name))
            check(sha(p)==digest,name)
        for file in ("Model523.lean","Simulation523.lean"):
            check((HERE/file).read_bytes()==(out/file).read_bytes(),file)
        for mode in ("fast","debug"):
            edges = json.loads((out/(mode+".edges.json")).read_text())
            got = {(a,b,tuple(map(tuple,rows))) for a,b,rows in edges}
            check(len(got)==len(edges)==123 and got==set(expected(mode=="debug")),mode)
            check(len(set((out/(mode+".txt")).read_text().splitlines()))==2469,mode)
            stress = (out/(mode+".stress")).read_text().splitlines()
            check(stress==["PASS 523 stress 1 100001","PASS 523 stress 8 100001"],"stress")
        (base/"traces523.json").write_bytes((HERE/"traces523.json").read_bytes())
        for name, script, args in [("Generated","lower",["generate"]),
                                   ("Mutants","mutations",[]),("Histories","captures",[])]:
            data = subprocess.check_output([sys.executable,HERE/(script+"523.py"),*args],cwd=base)
            check(data==(out/(name+"523.lean")).read_bytes(),name)
        groups = Counter()
        for name in ("Simulation523","Mutants523","Histories523"):
            src = (out/(name+".lean")).read_text()
            names = re.findall(r"^theorem (\w+)",src,re.M)
            log = (out/(name+".log")).read_text()
            check("sorryAx" not in log and len(set(names))==len(names),name)
            for target in names:
                hits = re.findall(rf"'P523\.{target}'\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)",log)
                check(len(hits)==1 and set(filter(None,map(str.strip,hits[0].split(",")))) <=
                      {"propext","Classical.choice","Quot.sound"},target)
                groups[name]+=1
        check("PASS 523 exact sets" in (out/"Simulation523.log").read_text(),"differential")
        check(dict(groups)==manifest["counts"],"proof counts")
        print("PASS 523 archive, independent edge enumeration, Lean source replay and reports",groups)


if __name__=="__main__":
    audit(Path(sys.argv[1]),Path(sys.argv[2]) if len(sys.argv)>2 else None)
