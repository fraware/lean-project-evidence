"""Translate full ordered Loom records to kernel-checkable graph certificates."""
import json
from pathlib import Path
import sys


def require(ok, label):
    if not ok:
        raise ValueError(label)


def action(t, row):
    kind, x, y, v, ok, fail = row
    if kind in (0, 6):
        require((x, y, ok, fail) == (0, 0, 1, 0), "load ordering")
        return f".probe {v} true" if kind == 6 else f".load {v} true"
    if kind in (1, 2):
        require((x, y, ok, fail) in ((3, 1, 1, 1), (1, 5, 0, 1)), "CAS branch")
        if kind == 1:
            return f".fail {x} {v} true"
        require(v == x, "successful comparison")
        return ".claim" if x == 3 else ".queue"
    if kind == 3:
        require((x, y, ok, fail) == (0, 0, 2, 0), "release swap")
        return f".publish {v} true"
    require((x, y, ok, fail) == (0, 0, 0, 0), "payload event")
    if kind == 4:
        require(t == v, "initializer identity")
        return ".fill"
    require(kind == 5, "event type")
    return ".useData"


def literal(events):
    return "[" + ", ".join(reversed(events)) + "]"


def graph(w, r, q, mo, left, right):
    updates = literal([f"⟨{t},{old},{new}⟩" for t, old, new in mo])
    return f"pair {w} {r} {q} {updates} {literal(left)} {literal(right)}"


def main(file, outer):
    core_rows = Path(file).read_text().splitlines()
    outer_rows = Path(outer).read_text().splitlines()
    require(core_rows and outer_rows, "both scopes required")
    rows = core_rows + outer_rows
    require(len(rows) > 0, "missing records")
    print("import Certificates519\nnamespace P519\nopen P516 P517 P518")
    counts = {}
    kinds = set()
    for number, line in enumerate(rows):
        require(line.startswith("GRAPH519 "), "record prefix")
        r, mo, left, right = json.loads(line[9:])
        require(r in (1, 2) and len(mo) in (2, 3), "roles")
        who = [t for t, xs in enumerate((left, right), 1) for x in xs if x[0] == 4]
        require(len(who) == 1, "one initializer")
        w = who[0]
        require(r != w, "initializer passed as reader")
        waiters = [t for t, _, value in mo if value == 5]
        require(len(waiters) <= 1, "duplicate queue")
        q = f"(some {waiters[0]})" if waiters else "none"
        streams = []
        for t, xs in enumerate((left, right), 1):
            require(all(len(x) == 6 and all(type(n) is int and n >= 0 for n in x)
                        for x in xs), "malformed record")
            require(xs[0][0] == (6 if number >= len(core_rows) else 0), "entry scope")
            require(xs[-1][0] == 5 and xs[-1][3] == w, "payload result")
            streams.append([action(t, x) for x in xs])
        kinds.add((left, right)[r-1][-2][0])
        expr = graph(w, r, q, mo, *streams)
        counts[expr] = counts.get(expr, 0) + 1
    require(kinds == {0, 1, 6}, "must cover completion via both load and failed CAS")
    for i, (expr, count) in enumerate(sorted(counts.items())):
        print(f"""-- {count} recorded execution(s)
def history{i} : Graph := {expr}
theorem witness{i} : Published history{i} ∧
    ∃ p, Runs history{i}.mo.reverse (current history{i}.mo) p ∧
      p history{i}.reader = .loaded 0 := by
  apply readerRun
  unfold history{i}
  apply certify
  decide +kernel
#print axioms witness{i}""")
    # Change one obligation at a time in a legal reference trace.
    w, r = 1, 2
    mo = [[1, 3, 1], [1, 1, 0]]
    left = [".load 3 true", ".claim", ".fill", ".publish 1 true", ".useData"]
    right = [".load 3 true", ".fail 3 0 true", ".useData"]
    def case(name, a=left, b=right, reader=r, order=mo, queue="none"):
        expr = graph(w, reader, queue, order, a, b)
        print(f"""def bad{name} : Graph := {expr}
theorem reject{name} : ¬ Valid bad{name} := by
  apply reject
  decide +kernel
#print axioms reject{name}""")
    print(f"""theorem baseline : Valid ({graph(w,r,"none",mo,left,right)}) := by
  apply certify
  decide +kernel
#print axioms baseline""")
    case("Missing", b=[".useData"])
    case("Reader", reader=1)
    case("NoAcquire", b=[".load 0 false", ".useData"])
    case("FailRelaxed", b=[right[0], ".fail 3 0 false", right[-1]])
    case("NoRelease", a=left[:3]+[".publish 1 false", left[-1]])
    case("NoFill", a=left[:2]+left[3:])
    case("Reorder", order=mo[::-1])
    case("Twice", order=mo+[mo[-1]])
    case("Stale", b=[".load 3 true", ".useData"])
    case("BadExpected", b=[right[0], ".fail 1 0 true", right[-1]])
    case("GhostQueue", order=[mo[0],[2,1,5],[1,5,0]],queue="(some 2)",
         a=left[:3]+[".publish 5 true",left[-1]])
    case("Backwards", b=[".load 1 true",".fail 1 3 true",".fail 3 0 true",".useData"])
    case("NoUse", b=right[:-1])
    case("WeakProbe", b=[".probe 0 false", ".useData"])
    case("ProbeCAS", b=[".probe 3 true", ".fail 3 0 true", ".useData"])
    case("LostProbe", b=[".probe 3 true", ".load 0 true", ".useData"])
    case("AfterComplete", b=[".probe 0 true", ".probe 0 true", ".useData"])
    print("end P519")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
