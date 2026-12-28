"""Translate the fixed P5.29 machine observations into raw interpreter input.

Use the P5.29 action labels and ranks only as independent expected results.
The archive must first pass review529.py. Reject ambiguity rather than infer
a reads-from edge when repeated values have multiple candidate sources.
"""
import json
from pathlib import Path


def load(name):
    return json.loads(Path(name).read_bytes())


def unique(writes, value):
    candidates = [stamp for stamp, v in writes if value == v]
    if len(candidates) != 1:
        raise ValueError(f"unresolved reads-from for {value}: {candidates}")
    return candidates[0]


def generate():
    ledger = load("replay528.json")["allocation"]
    cap, base, size = ledger["capacity"], ledger["base"], ledger["length"]
    if ledger["ticket"] != 1:
        raise ValueError("fixed archive starts at the first ledger ticket")
    commands = []
    writes = [(0, 3)]
    stamp = 0
    for i in range(2):
        c = load(f"once.{i}.json")
        for hit in c["hits"]:
            stamp += 1
            if hit["index"] != 3:
                continue
            t = hit["thread"]
            state = hit["words"][3]
            raw = bytes.fromhex(hit["prior"])
            if raw.endswith(bytes.fromhex("f00fb113")):
                old = hit["regs"]["rax"] & 0xffffffff
                desired = hit["regs"]["rdx"] & 0xffffffff
                if old != writes[-1][1] or desired != state or old == state:
                    raise ValueError("unexpected claim")
                op = f".atomic {stamp} {t} (.cas {old} {desired} true {unique(writes,old)})"
                writes.append((stamp,state))
            elif raw.endswith(bytes.fromhex("8703")):
                if hit["regs"]["rax"] & 0xffffffff != writes[-1][1] or state != 0:
                    raise ValueError("unexpected swap")
                k, p, n, _ = hit["words"]
                op = f".finish {stamp} {t} ⟨0,{p},{n},{k}⟩"
                writes.append((stamp,state))
            else:
                src = unique(writes,state)
                op = f".atomic {stamp} {t} (.load {src})"
                if i == 1 and raw.endswith(bytes.fromhex("8b05c2177a00")):
                    reader = (len(commands),t,stamp,src)
            commands.append(op)
        stamp += 1
    cut, t, tick, src = reader
    expected = load("publication529.json")["actions"]
    if cut != 8 or len(commands) != len(expected):
        raise ValueError("unexpected path")
    print("""import Session530
namespace Replay530
open Session530 Translate529
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192""")
    print("def observed : List Command := [" + ",\n  ".join(commands) + "]")
    print("def expected : List Action := [" + ",\n  ".join(
        f"⟨{e['stamp']},{e['thread']},{e['rank']},.{e['op']}⟩" for e in expected) + "]")
    print(f"""
def request : Request := ⟨observed.take {cut},{t},{tick},{src},[]⟩
def select (r : Request) := Session530.check initial {base} {size} {cap} r

theorem rows :
    (Machine530.run (observed.filterMap atom)).map (fun s => s.rows.reverse) =
    some expected := by decide +kernel

theorem accepted : (select request).isSome = true := by decide +kernel

theorem linked : ∃ s, select request = some s ∧ Linked s request ∧
    Live initial {base} request := by
  obtain ⟨s,h⟩ := Option.isSome_iff_exists.mp accepted
  have res := Session530.sound h
  exact ⟨s,h,res.2.2.2.2,res.2.2.2.1⟩

theorem controls :
    (select {{request with fromId := 5}}).isSome = false ∧
    (select {{request with throughReturn := [.clear 0]}}).isSome = false ∧
    (select {{request with beforeUse := request.beforeUse.set 5
      (.finish 8 5 ⟨1,{base},{size},{cap}⟩)}}).isSome = false := by decide +kernel

#print axioms rows
#print axioms accepted
#print axioms linked
#print axioms controls
end Replay530""")


if __name__ == "__main__":
    try:
        unique([(0,3),(1,1),(2,2),(3,1)],1)
    except ValueError:
        pass
    else:
        raise RuntimeError("ambiguous read admitted")
    generate()
