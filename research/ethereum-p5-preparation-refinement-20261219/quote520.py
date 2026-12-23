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
    phase (acquireRow{history} :: prior{history}) = .sealedBy {made[1][0]} useRow{history}.src ∧
    fills (useRow{history} :: acquireRow{history} :: prior{history}) = [{made[1][0]}] ∧
    useRow{history}.tid = 3 ∧ useRow{history}.src = 10 ∧
    Protected {old} {generation} buffer{i} (install m (P517.init call{i} buffer{i})) ∧
    EntryPre (install m (P517.init call{i} buffer{i})) call{i}.ctx
      (areas call{i} buffer{i}) call{i}.bytes buffer{i}.words call{i}.pub :=
  ⟨by decide +kernel,by decide +kernel,rfl,rfl,loan{i} m,(frame{i} m).2.2⟩
#print axioms payload{i}""")


root = Path(sys.argv[1])
logs = sorted(root.glob("*.log"))
require(len(logs) == 16, "expected ten native and six interpreter runs")
print("""import Caller520
namespace P520
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518
set_option maxRecDepth 16384
set_option maxHeartbeats 6000000""")
seen = {}
frames = []
for i, path in enumerate(logs):
    log = path.read_text()
    events = [json.loads(x) for x in re.findall(r"^EVENT520 (.*)$",log,re.M)]
    require(all(len(r)==9 and all(type(n) is int and n>=0 for n in r) for r in events),path)
    require([r[5] for r in events if r[6]] == [1,2,1,2,1,5,2,1,5,0],path)
    require([r[0] for r in events if r[5]==2 and r[6]] == [3,7,3],path)
    key = quote(events)
    seen.setdefault(key,events)
    frames.append((i,log,list(seen).index(key)))
for i, events in enumerate(seen.values()):
    a, u = map(row,events[-2:])
    print(f"""def prior{i} : List Row := {quote(events[:-2])}
def useRow{i} : Row := {u}
def acquireRow{i} : Row := {a}
theorem history{i} : terminal useRow{i} acquireRow{i} prior{i} = true ∧
    linear (useRow{i} :: acquireRow{i} :: prior{i}) = true := by decide +kernel
#print axioms history{i}
theorem link{i} :
    ∃ t, phase (acquireRow{i} :: prior{i}) = .sealedBy t useRow{i}.src ∧
      fills (useRow{i} :: acquireRow{i} :: prior{i}) = [t] :=
  singleOwner history{i}.2 rfl
#print axioms link{i}""")

for args in frames:
    frame(*args)

base = next(iter(seen.values()))
def altered(name, pred, column, value):
    data = [x.copy() for x in base]
    target = next(x for x in data if pred(x))
    require(target[column] != value, name)
    target[column] = value
    print(f"""theorem reject{name} : accepts {quote(data)} = false := by decide +kernel
#print axioms reject{name}""")

altered("PoisonAlias",lambda r:r[0]==0 and r[2]==4,2,2)
altered("RunningAlias",lambda r:r[6]==6,2,1)
altered("QueuedAlias",lambda r:r[6]==10,2,6)
altered("RepeatedId",lambda r:r[6]==8,6,5)
altered("UnwindPublishes",lambda r:r[0]==7,5,0)
altered("ReleaseRelaxed",lambda r:r[6]==10,7,0)
altered("AcquireRelaxed",lambda r:r[1]==3 and r[0]==0,7,0)
altered("WrongOwner",lambda r:r[6]==10,1,1)
altered("LostFill",lambda r:r[0]==4,0,6)
print("end P520")
