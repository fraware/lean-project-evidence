"""Generate per-thread control witnesses for the distinct Loom RMW projections.

Silent reads here are reconstructed possibilities, not a capture of all reads.
The actual modifications and thread numbers are the theorem indices.
"""
import json
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_text().splitlines()
if len(lines) != 4 or len(set(lines)) != 4:
    raise ValueError("incomplete projection set")
print("import Threads517\nnamespace P517\nopen P516")
seen = set()
for i,line in enumerate(lines):
    if not line.startswith("EXEC517 "):
        raise ValueError(line)
    rows = json.loads(line[8:])
    owner = rows[0][0]
    other = 3-owner
    if owner not in (1,2) or len(rows) not in (2,3):
        raise ValueError(rows)
    seen.add((owner,len(rows)))
    literal = ", ".join(f"⟨{t},{x},{y}⟩" for t,x,y in rows)
    print(f"""theorem trace{i} : ∃ p, Runs [{literal}] 0 p ∧ p {other} = .loaded 0 := by
  have a := Runs.read {owner} 3 .start (by unfold owns; decide) (.inl rfl)
  have b := Runs.claim {owner} a rfl (.inl rfl)""")
    if len(rows) == 3:
        print(f"""  have c := Runs.read {other} 1 b (by unfold owns; decide) (.inr ⟨⟨{owner},3,1⟩,by decide,rfl⟩)
  have d := Runs.mark {other} c rfl""")
    else:
        print("  have d := b")
    old = 5 if len(rows)==3 else 1
    print(f"""  have e := Runs.publish {owner} (Runs.fill {owner} d rfl) rfl
  have f := Runs.read {other} 0 e (by unfold owns; decide) (.inr ⟨⟨{owner},{old},0⟩,by decide,rfl⟩)
  exact ⟨_,f,rfl⟩
#print axioms trace{i}""")
if len(seen)!=4:
    raise ValueError("missing winner or queue branch")
print("end P517")
