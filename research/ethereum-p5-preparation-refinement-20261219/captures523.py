"""Factor the frozen P5.22 histories, retaining frame boundaries per actor."""
from pathlib import Path
import json

root = Path("evidence")
data = json.loads(Path("traces523.json").read_text())
tables = {mode:json.loads((root/(mode+".edges.json")).read_text()) for mode in ("fast","debug")}
known = {}


def factor(mode, rows):
    pos, state, chain = 0, 6, []
    while pos < len(rows):
        if state in (11,12):
            chain.append("caught" if state==12 else "retry")
            state=6
        if state==6 and rows[pos]==[0,2,0,0,1,0]:
            chain.append("probe")
            pos+=1
            continue
        edge, = [e for e in tables[mode] if e[0]==state and rows[pos:pos+len(e[2])]==e[2]]
        key = (mode,json.dumps(edge))
        if key not in known:
            known[key] = len(known)
        chain.append(known[key])
        pos+=len(edge[2])
        state=edge[1]
    if state not in (7,8,9,10):
        raise ValueError(state)
    return state,chain


print("""import Simulation523
namespace P523
open P520 P522
set_option maxRecDepth 16384
set_option maxHeartbeats 32000000
""")
cases=[]
for i,rs in enumerate(data["histories"]):
    mode, = set("fast" if k.startswith("native") else "debug" for k,v in data["runs"].items() if v==i)
    paths=[]
    for tid in (1,2,3):
        local = [[r[0],r[3],r[4],r[5],r[7],r[8]] for r in rs if r[1]==tid]
        paths.append(factor(mode,local))
    cases.append((i,rs,str(mode=="debug").lower(),paths))
for (mode,raw),n in known.items():
    s,t,rows=json.loads(raw)
    body=",".join("row "+" ".join(map(str,r)) for r in rows)
    d=str(mode=="debug").lower()
    print(f"""def e{n} : Edge := ⟨{s},⟨{t},[{body}]⟩⟩
theorem edge{n} : some e{n} ∈ casesFor {d} := by decide +kernel
#print axioms edge{n}""")

for i,rs,d,paths in cases:
    raw=",".join("⟨"+",".join(map(str,r))+"⟩" for r in reversed(rs))
    print(f"""def trace{i} : List Row := [{raw}]
theorem factors{i} : FromCuts {d} trace{i} := by
  intro t""")
    for tid,(dest,path) in enumerate(paths,1):
        print(f"""  by_cases h{tid} : t = {tid}
  · subst t
    have q0 : Reach {d} 6 [] := .initial""")
        for j,k in enumerate(path):
            action=f"take (e := e{k}) q{j} edge{k}" if isinstance(k,int) else f"{k} q{j}"
            print(f"    have q{j+1} := Reach.{action}")
        print(f"    exact ⟨{dest},[],q{len(path)}⟩")
    print(f"""  have actors : (trace{i}.map Row.tid).all (fun n => n == 1 || n == 2 || n == 3) = true := by decide +kernel
  have empty : view t trace{i} = [] := by
    apply List.filter_eq_nil_iff.mpr
    intro r hr
    have nums := List.all_eq_true.mp actors r.tid (List.mem_map.mpr ⟨r,hr,rfl⟩)
    simp at nums
    simp
    omega
  rw [empty]
  exact ⟨6,[],.initial⟩
#print axioms factors{i}
theorem restored{i} : control {d} trace{i} = true := by
  apply controlFromCuts factors{i}
  have ok : trace{i}.all (fun r => r.id == if change r then r.src+1 else 0) = true := by decide +kernel
  exact fun r hr => beq_iff_eq.mp (List.all_eq_true.mp ok r hr)
#print axioms restored{i}""")
print("end P523")
