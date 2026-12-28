"""Generate concrete Lean clauses from a replay, using exact prior definitions."""
import json
from pathlib import Path

here = Path(__file__).resolve().parent
arena = (here / "Arena516.lean").read_text()
entry = (here / "Entry515.lean").read_text()
report = json.loads(Path("replay528.json").read_text())
alloc = report["allocation"]
print("import Std\nnamespace Capture528")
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
print("end Capture528")
