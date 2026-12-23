"""Translate observed completed loads and modifications to Lean goals."""
import json
from pathlib import Path
import sys

lines = Path(sys.argv[1]).read_text().splitlines()
if len(set(lines)) != 4 or len(lines) != 4:
    raise ValueError("unexpected projection count")
print("import Projection518\nnamespace P518\nopen P516 P517")
for i, line in enumerate(lines):
    tag, reader, body = line.split(" ", 2)
    rows = json.loads(body)
    if tag != "READ518" or reader not in ("1", "2") or len(rows) not in (2, 3):
        raise ValueError(line)
    if [j for j, (_, _, v) in enumerate(rows) if v == 0] != [len(rows)-1]:
        raise ValueError("expected exactly one final publication")
    if rows[-1][0] == int(reader):
        raise ValueError("initializer and reader confused")
    participants = {t for t, _, _ in rows}
    if not participants <= {1, 2}:
        raise ValueError("unexpected participant")
    facts = ",".join(name for t, name in [(1, "h"), (2, "k")] if t in participants)
    literal = ", ".join(f"⟨{t},{x},{y}⟩" for t,x,y in reversed(rows))
    print(f"""def mo{i} : List Rmw := [{literal}]
theorem observed{i} :
    ∃ p, Runs mo{i}.reverse (current mo{i}) p ∧ p {reader} = .loaded 0 := by
  have ok : LocalOK mo{i} := by
    intro u
    by_cases h : 1 = u
    · subst u; decide +kernel
    by_cases k : 2 = u
    · subst u; decide +kernel
    simp [thread,mo{i},{facts},runThread]
  have ord : predecessor mo{i} := by simp [predecessor,mo{i},current]
  exact (actualSource (r := ⟨{reader},0,0⟩) ord ok ⟨_,rfl,rfl⟩ rfl).2
#print axioms observed{i}""")
print("end P518")
