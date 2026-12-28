"""Translate a joint531 release log into the Lean definitions of one witness.

The plan template covers the no-retry path in the frozen test. Reject other
paths explicitly. Lean independently checks the plan against reconstruction.
"""
import json
from pathlib import Path
import sys


def render(lines):
    def one(tag):
        [body] = [row[len(tag) + 1:] for row in lines if row.startswith(tag + " ")]
        return body

    ticket, base, length, capacity = map(int, one("DATA").split())
    words = json.loads(one("WORDS"))
    if len(words) != length or not 0 < length <= capacity or ticket < 1:
        raise ValueError("invalid vector descriptor")
    events = []
    for row in lines:
        if row.startswith("EVENT "):
            t, p, size, op = map(int, row.split()[1:])
            if (t, p, size) != (ticket, base, capacity * 8):
                raise ValueError("event describes another allocation")
            events.append(op)
    if (len(events) != 6 or events[0] != 0 or events[-1] != 5
            or sorted(events[1:3]) != [1, 3] or sorted(events[3:5]) != [2, 4]):
        raise ValueError("missing overlap or invalid lifetime")
    left, right = json.loads(one("OBS"))
    if (left != [[0, 3, 0, 0, 0]] * 3 + [[1, 3, 3, 1, 1], [2, 1, 0, 0, 0]]
            or right != [[0, 0, 0, 0, 0]]):
        raise ValueError("plan template covers only the sampled fast path")
    tags = ",".join(map(str, events))
    return f"""def words : List UInt64 := {words}
def key : Lease531.Key := ⟨{ticket},{base},{capacity * 8}⟩
def lifetime : List Lease531.Event := [{tags}].map (key, ·)
def left : List Obs := [⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,
  ⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 0⟩]
def right : List Obs := [⟨2,0,.load⟩]"""


if __name__ == "__main__":
    log = Path(sys.argv[1]).read_text()
    source = Path(__file__).with_name("Joined531.lean").read_text()
    defs = source[source.index("def words"):source.index("-- Omit")].strip()
    if render(log.splitlines()) != defs:
        raise ValueError("Lean projection diverges from release.log")
    for needle, change in [("EVENT 2 ", "EVENT 3 "), ("512 1", "512 2"),
                           ("[[0, 0, 0", "[[0, 1, 0"), ("WORDS [2", "WORDS [3")]:
        altered = log.replace(needle, change, 1)
        try:
            if render(altered.splitlines()) == defs:
                raise RuntimeError(f"control survived: {needle}")
        except ValueError:
            pass
    print("PASS 531 matched frozen joint capture, rejected four mutations")
