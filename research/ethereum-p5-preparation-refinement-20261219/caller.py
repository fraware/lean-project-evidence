"""Read normal successors from rustc's printed prepare body, retaining switch order."""
import json
from pathlib import Path
import re
import sys


def successors(line):
    if line in {"return;", "unreachable;"}:
        return []
    jump = re.fullmatch(r"goto -> bb(\d+);", line)
    call = re.search(r" -> \[return: bb(\d+), unwind(?:: bb\d+| continue)\];$", line)
    switch = re.fullmatch(
        r"switchInt\(move _\d+\) -> \[0: bb(\d+), 1: bb(\d+), otherwise: bb(\d+)\];", line)
    match = jump or call or switch
    if not match:
        raise ValueError(f"unknown terminator {line}")
    return list(map(int, match.groups()))


def read_graph(text):
    blocks = re.findall(r"^    bb(\d+)( \(cleanup\))?: \{\n(.*?)^    \}", text, re.S | re.M)
    if [int(n) for n, _, _ in blocks] != list(range(49)):
        raise ValueError("unexpected block numbers")
    if [int(n) for n, cleanup, _ in blocks if cleanup] != list(range(40, 48)):
        raise ValueError("unexpected cleanup set")
    for n, cleanup, body in blocks:
        if not cleanup and not body.strip():
            raise ValueError(f"empty block in bb{n}")
    return {int(n): successors(body.strip().splitlines()[-1].strip())
            for n, cleanup, body in blocks if not cleanup}


def main(root):
    raw = (root / "prepare.mir").read_bytes().decode("ascii")
    body = raw.split("fn prepare::", 1)[0]
    graph = read_graph(body)
    lines = ["namespace Caller", "def edges : Nat → List Nat"]
    for n, targets in graph.items():
        lines.append(f"  | {n} => {targets}")
    lines += ["  | _ => []", "def body : List String := " + json.dumps(body.splitlines(), indent=2),
              "end Caller"]
    (root / "Caller.lean").write_text("\n".join(lines) + "\n")
    print("normal blocks", len(graph), "successor slots", sum(map(len, graph.values())))
    # Redirect each non-unwinding edge in isolation and check that extraction observes it.
    count = 0
    for n, targets in graph.items():
        start = body.index(f"    bb{n}: {{\n")
        stop = body.index("\n    }", start)
        for i, target in enumerate(targets):
            sites = list(re.finditer(r"bb\d+", body[start:stop]))
            site = sites[1+i]
            if site.group() != f"bb{target}":
                raise ValueError("unexpected edge position")
            mutant = body[:start+site.start()] + "bb99" + body[start+site.end():]
            changed = read_graph(mutant)
            expected = targets.copy()
            expected[i] = 99
            if changed != (graph | {n: expected}):
                raise ValueError("edge extraction failed")
            count += 1
    print("isolated successor edits observed", count)


if __name__ == "__main__":
    main(Path(sys.argv[1]))
