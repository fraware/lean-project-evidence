"""Quote every distinct ordered history and one concrete typed call per run."""
from pathlib import Path
import json
import re
import sys


def require(ok, label):
    if not ok:
        raise ValueError(label)


def row(r):
    return "⟨" + ",".join(map(str, r)) + "⟩"


def quote(rows):
    return "[" + ",".join(row(r) for r in reversed(rows)) + "]"


def frame(i, log, history):
    match = re.search(r"^DATA520 (\d+) (\[.*?\]) (\[.*\])$", log, re.M)
    guest, code, words = match.groups()
    loans = re.findall(r"^BORROW520 (\d+) (\d+) (\d+) (\d+) (\d+)$", log, re.M)
    require(sorted(x[0] for x in loans) == ["1", "2", "3"], "borrowers")
    require(len(set(x[1:] for x in loans)) == 1, "changed allocation")
    _, generation, base, size, capacity = loans[0]
    require(int(size) == len(json.loads(words)), "word count")
    contexts = re.findall(r"^FRAME520 (\d+) (\d+) (\d+) (\[.*\])$", log, re.M)
    require(sorted(x[0] for x in contexts) == ["1", "2", "3"], "frames")
    require(len(set(x[1] for x in contexts)) == 1, "object moved")
    for tid, obj, addr, raw in contexts:
        header = json.loads(raw)
        require(header == [header[0],3,int(base),int(size),0,0,0,0,header[8],8], "wire")
        if tid == "3":
            final = (obj,addr,header)
    obj, addr, header = final
    require(f"PASS 520 retry unwind queue publication and teardown {generation} {base}" in log,
            "missing teardown")
    made = re.findall(r"^CREATE520 (\d+) (\d+) (\d+) (\d+) (\d+) (\[.*\])$",log,re.M)
    require(len(made)==2 and made[1]==("2",generation,base,size,capacity,words),
            "prepared storage differs at use")
    require(made[0][0]=="1" and made[0][-1]==words,"different failed candidate")
    if generation != "0":
        old = re.search(r"^DISCARD520 (\d+) ", log, re.M).group(1)
        require(0 < int(old) < int(generation) and old==made[0][1], "allocation generation")
    print(f"""def guest{i} : Guest := ⟨{guest},{code}⟩
def buffer{i} : Buffer := ⟨{obj},{base},{capacity},{words}⟩
def call{i} : Call := ⟨{addr},⟨2,{header[0]}⟩,⟨3,{header[8]}⟩,[1,2,3],Vector.replicate 4 0,8⟩
theorem frame{i} (m : Mem 64) :
    Layout guest{i} buffer{i} ∧ ten call{i} buffer{i} = {header} ∧
    EntryPre (install m (P517.init call{i} buffer{i})) call{i}.ctx
      (areas call{i} buffer{i}) call{i}.bytes buffer{i}.words call{i}.pub := by
  have layout : Layout guest{i} buffer{i} := by unfold Layout; decide +kernel
  have ranges : Ranges call{i} buffer{i} := by
    unfold Ranges Good ApartN
    decide +kernel
  exact ⟨layout,by decide +kernel,image m ranges layout.2.2.2.1⟩
#print axioms frame{i}""")
    if generation != "0":
        print(f"""theorem loan{i} (m : Mem 64) :
    Protected {old} {generation} buffer{i} (install m (P517.init call{i} buffer{i})) :=
  protectedLoan (by decide +kernel) _ _
#print axioms loan{i}
theorem payload{i} (m : Mem 64) :
    Linked useRow{history} acquireRow{history} prior{history} publisher{history} ∧
    publisher{history}.tid = {made[1][0]} ∧ useRow{history}.tid = 3 ∧
    Protected {old} {generation} buffer{i} (install m (P517.init call{i} buffer{i})) ∧
    EntryPre (install m (P517.init call{i} buffer{i})) call{i}.ctx
      (areas call{i} buffer{i}) call{i}.bytes buffer{i}.words call{i}.pub :=
  ⟨handoff history{history},rfl,rfl,loan{i} m,(frame{i} m).2.2⟩
#print axioms payload{i}""")


root = Path(sys.argv[1])
logs = sorted(root.glob("*.log"))
require(len(logs) == 16, "expected ten native and six interpreter runs")
print("""import Caller522
namespace P522
open P520
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518
set_option maxRecDepth 16384
set_option maxHeartbeats 32000000""")
seen = {}
frames = []
for i, path in enumerate(logs):
    log = path.read_text()
    events = [json.loads(x) for x in re.findall(r"^EVENT520 (.*)$",log,re.M)]
    require(all(len(r)==9 and all(type(n) is int and n>=0 for n in r) for r in events),path)
    require([r[5] for r in events if r[6]] == [1,2,1,2,1,5,2,1,5,0],path)
    require([r[0] for r in events if r[5]==2 and r[6]] == [3,7,3],path)
    require(all(sum(r[0]==op for r in events)==2 for op in (8,9,10)), "wait/wake")
    debug = not path.name.startswith("native")
    key = (debug,quote(events))
    seen.setdefault(key,events)
    frames.append((i,log,list(seen).index(key)))

def emit(i, events, debug):
    a, u = map(row,events[-2:])
    tick = next(j for j,r in enumerate(events) if r[6]==10)
    r = events[tick]
    print(f"""def prior{i} : List Row := {quote(events[:-2])}
def useRow{i} : Row := {u}
def acquireRow{i} : Row := {a}
def publisher{i} := event {tick} ({row(r)} : Row)
theorem history{i} : Checked {str(debug).lower()} useRow{i} acquireRow{i} prior{i} publisher{i} := by
  unfold Checked
  decide +kernel
#print axioms history{i}
theorem link{i} : Linked useRow{i} acquireRow{i} prior{i} publisher{i} :=
  handoff history{i}
#print axioms link{i}""")

for i, ((debug,_),events) in enumerate(seen.items()):
    emit(i,events,debug)
for args in frames:
    frame(*args)

base = next(iter(seen.values()))
def altered(name, op, col, val, debug=False):
    data = [x.copy() for x in (next(v for (d,_),v in seen.items() if d) if debug else base)]
    target = next(x for x in data if x[0]==op)
    require(target[col]!=val,name)
    target[col] = val
    print(f"""theorem reject{name} : control {str(debug).lower()} {quote(data)} = false := by decide +kernel
#print axioms reject{name}""")

altered("MissingWait",8,0,9)
altered("MissingReturn",9,0,8)
altered("MissingWake",10,0,6)
altered("FailedOperand",1,4,0,True)
altered("PoisonPublish",7,5,0)
altered("FillOwner",4,1,1)
altered("Release",3,7,0)
altered("Acquire",0,7,0)
# Change the source of the first thread-2 load, leaving its value intact.
# The resulting graph is a counterfactual, outside the serialized recorder.
for k in (1,3):
    data = [r.copy() for r in base]
    idx = next(j for j,r in enumerate(data) if r[:2]==[0,2])
    require(data[idx][2:4]==[5,1],"older running")
    data[idx][2] = k
    emit(f"Weak{k}",data,False)
    data[idx][2] = 5
    data[idx+1][2] = k
    print(f"""theorem rejectRegression{k} : P521.valid (graph {quote(data)}) = false := by decide +kernel
#print axioms rejectRegression{k}""")
print("end P522")
