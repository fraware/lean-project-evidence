"""Generate concrete Lean clauses from a replay, using exact prior definitions."""
import json
from pathlib import Path

here = Path(__file__).resolve().parent
arena = (here / "Arena516.lean").read_text()
entry = (here / "Entry515.lean").read_text()
report = json.loads(Path("replay528.json").read_text())
alloc = report["allocation"]
print("import Ledger529\nnamespace Capture529")
print(arena[arena.index("abbrev ApartN"):arena.index("def ledger")])
print(entry[entry.index("def octets"):entry.index("theorem little")])
for i, call in enumerate(report["calls"]):
    raw = list(Path(f"ctx.{i}.bin").read_bytes())
    ctx = call["ctx"]
    p, n, base, size, *_, work, count = call["words"]
    length, pointer = call["loads"]
    print(f"""
theorem call{i} :
    Good {ctx} {p} {n} {base} {alloc['capacity']} {work} {count} ∧
    {size} ≤ {alloc['capacity']} ∧
    ({call['words']} : List UInt64).flatMap octets = {raw} ∧
    {length['regs']['rdi']} + 24 = {ctx} + 8*3 ∧
    {pointer['regs']['rdi']} + 16 = {ctx} + 8*2 ∧
    {length['regs']['rsi']} = {size} ∧ {size} = {alloc['length']} ∧
    {pointer['regs']['rax']} = {base} ∧ {base} = {alloc['base']} := by
  decide +kernel
#print axioms call{i}""")
print("end Capture529")

def show_graph(summary):
    def act(a):
        return f"⟨{a['stamp']}, {a['thread']}, {a['rank']}, .{a['op']}⟩"
    rows = summary["actions"]
    publication, = [a for a in rows if a["op"] == "publish"]
    warm = [a for a in rows if a["call"] == 1 and a["op"] == "load"][1]
    print("""
namespace Trace529
open Translate529 P521 Visibility528
def value : Nat → Nat
  | 0 => 3
  | 1 => 1
  | _ => 0
def acts : List Action := [""" + ",\n  ".join(map(act, rows)) + "]")
    first, second = report["calls"]
    print(f"""
def pub : Action := {act(publication)}
def reader : Action := {act(warm)}
def slot : Access := ⟨{summary['threads'][0]}, {summary['slotStamp']}, {summary['slot']}⟩
def useSite : Access := ⟨{summary['threads'][1]}, {summary['useStamp']}, {summary['slot']}⟩
def events := acts.map (emit value)
theorem ranked : Ranked acts value := by
  constructor <;> decide +kernel

theorem ordered :
    rf (emit value pub) (emit value reader) ∧
    (∀ z ∈ events, rf z (emit value reader) → z = emit value pub) ∧
    PayloadHB events slot useSite := by
  have hw : emit value pub ∈ events := by decide +kernel
  have hr : emit value reader ∈ events := by decide +kernel
  have direct : rf (emit value pub) (emit value reader) := ⟨rfl,rfl,rfl⟩
  have ok : valid events = true := (Visibility528.projection (translate ranked)).1
  have sync : sw (emit value pub) (emit value reader) := ⟨rfl,rfl,rfl,by decide +kernel⟩
  refine ⟨direct,fun _ hz h => uniqueRF ok hz hw h direct,
    emit value pub,hw,emit value reader,hr,⟨rfl,by decide +kernel⟩,
    HB.sync hw hr sync,⟨rfl,by decide +kernel⟩⟩

def partialSlot : List Nat := {summary["stores"][0]["words"]}
def filledSlot : List Nat := {summary["stores"][1]["words"]}
def completed : List Nat := {summary["afterExchange"]}
def allocated : List Nat := [{alloc['capacity']}, {alloc['base']}, {alloc['length']}]
def coldHeader : List Nat := {first['words']}
def warmHeader : List Nat := {second['words']}

theorem descriptor :
    slot.slot = useSite.slot ∧
    allocated.take 2 ++ partialSlot.drop 2 = filledSlot ∧
    filledSlot[3]? = some 1 ∧ filledSlot.set 3 0 = completed ∧
    completed.take 3 = allocated ∧
    completed[1]? = some {summary['useBase']} ∧
    (completed.drop 1).take 2 = (coldHeader.drop 2).take 2 ∧
    (completed.drop 1).take 2 = (warmHeader.drop 2).take 2 ∧
    (coldHeader.drop 2).take 2 = [{first['loads'][1]['regs']['rax']}, {first['loads'][0]['regs']['rsi']}] ∧
    (warmHeader.drop 2).take 2 = [{second['loads'][1]['regs']['rax']}, {second['loads'][0]['regs']['rsi']}] := by
  decide +kernel

#print axioms descriptor
#print axioms ranked
#print axioms ordered
end Trace529""")

show_graph(json.loads(Path("publication529.json").read_text()))
