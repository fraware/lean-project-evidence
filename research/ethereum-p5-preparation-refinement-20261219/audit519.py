"""Independent check of P5.19 event records. No archived code is executed."""
from collections import Counter, defaultdict
from graphlib import TopologicalSorter
from hashlib import sha256
from pathlib import Path
import argparse
import json
import re
from zipfile import ZipFile


def require(test, label):
    if not test:
        raise ValueError(label)


def history(line, outer):
    require(line.startswith("GRAPH519 "), "prefix")
    r, mo, left, right = json.loads(line[9:])
    require(r in (1, 2), "reader")
    streams = {1: left, 2: right}
    po = defaultdict(set)
    operations = []
    writes = {}
    reads = []
    fills = []
    for t, stream in streams.items():
        require(stream and stream[-1][0] == 5, "no use")
        # Expected instruction is determined by the previous local return.
        expected = "first" if outer else "load"
        for i, row in enumerate(stream):
            n = t, i
            if i:
                po[t, i-1].add(n)
            k, x, y, value, ok, fail = row
            if k in (0, 6):
                require((x, y, ok, fail) == (0, 0, 1, 0), "load order")
                require((k == 6 and expected in ("first", "second")) or
                        (k == 0 and expected == "load"), "load position")
                reads.append((n, value))
                if k == 6 and value != 0:
                    expected = "second" if expected == "first" else "load"
                    continue
            elif k in (1, 2):
                require((expected, x, y, ok, fail) in
                        (("claim", 3, 1, 1, 1), ("queue", 1, 5, 0, 1)), "CAS")
                reads.append((n, value))
                if k == 2:
                    require(value == x and y not in writes, "CAS witness")
                    writes[y] = n
                    operations.append([t, x, y])
                    expected = "fill" if y == 1 else "load"
                    continue
            elif k == 3:
                require(expected == "publish" and (x, y, ok, fail) == (0, 0, 2, 0),
                        "exchange")
                require(y not in writes, "duplicate publication")
                writes[y] = n
                operations.append([t, value, y])
                reads.append((n, value))
                expected = "use"
                continue
            elif k == 4:
                require(expected == "fill" and row == [4, 0, 0, t, 0, 0], "fill")
                fills.append(n)
                expected = "publish"
                continue
            elif k == 5:
                require(expected == "use" and i == len(stream)-1, "premature use")
                expected = "done"
                continue
            else:
                raise ValueError("unknown event")
            expected = {0: "use", 3: "claim", 1: "queue", 5: "load"}[value]
        require(expected == "done", "unfinished")
    # Recover the order from the recorded successful operations using
    # unique predecessor values, before consulting the supplied order.
    current, recovered = 3, []
    rank = {3: 0}
    while operations:
        matches = [op for op in operations if op[1] == current]
        require(len(matches) == 1, "ambiguous or missing modification")
        op = matches[0]
        operations.remove(op)
        recovered.append(op)
        current = op[2]
        require(current not in rank, "repeated state in no-reset epoch")
        rank[current] = len(rank)
    require(recovered == mo and current == 0, "modification order mismatch")
    require(len(fills) == 1 and fills[0][0] == writes[0][0] != r, "wrong reader")
    # Build order constraints independently of the payload visibility check.
    edges = {k: set(v) for k, v in po.items()}
    for n, value in reads:
        require(value in rank, "unknown source")
        if value in writes:
            edges.setdefault(writes[value], set()).add(n)
        if rank[value] < len(mo):
            next_write = writes[mo[rank[value]][2]]
            if n != next_write:
                edges.setdefault(n, set()).add(next_write)
    # Sorting the reverse graph is sufficient for cycle detection.
    list(TopologicalSorter(edges).static_order())
    completed = [(n, v) for n, v in reads if v == 0]
    require(completed == [((r, len(streams[r])-2), 0)], "completion occurrence")
    acquire = completed[0][0]
    po[writes[0]].add(acquire)
    reached, pending = set(), [fills[0]]
    while pending:
        n = pending.pop()
        if n not in reached:
            reached.add(n)
            pending.extend(po[n])
    for t, xs in streams.items():
        require((t, len(xs)-1) in reached, "no happens-before path")
        require(xs[-1] == [5, 0, 0, fills[0][0], 0, 0], "wrong payload")
    kind = streams[r][-2][0]
    return {0: "load", 1: "failed_CAS", 6: "outer_probe"}[kind]


def challenge(lines, outer):
    """Mutate complete raw histories without calling the Lean generator."""
    from copy import deepcopy
    rejected = Counter()
    for line in lines:
        raw = json.loads(line[9:])
        r = raw[0]
        changed = {}
        for tag in ("reader", "acquire", "release", "mo", "no_read", "payload", "fill"):
            other = deepcopy(raw)
            reader, writer = other[1+r], other[1+(3-r)]
            if tag == "reader":
                other[0] = 3-r
            elif tag == "acquire":
                reader[-2][5 if reader[-2][0] == 1 else 4] = 0
            elif tag == "release":
                writer[-2][4] = 0
            elif tag == "mo":
                other[1].reverse()
            elif tag == "no_read":
                del reader[-2]
            elif tag == "payload":
                reader[-1][3] = 0
            else:
                del writer[-3]
            changed[tag] = "GRAPH519 " + json.dumps(other)
        for tag, variant in changed.items():
            try:
                history(variant, outer)
            except ValueError:
                rejected[tag] += 1
            else:
                raise ValueError("missed alteration " + tag)
    return dict(rejected)


def audit(root, manifest):
    results = {}
    items = manifest["artifacts"]
    require(len(items) == 3 and {item["name"] for item in items} ==
            {"p519-weak", "p519-outer", "p519-contract"}, "incomplete archive set")
    for item in items:
        name = item["name"]
        path = root / (name + ".zip")
        require(sha256(path.read_bytes()).hexdigest() == item["sha256"], name)
        with ZipFile(path) as z:
            require(z.testzip() is None, name + " CRC")
            if name == "p519-contract":
                names = ["Graph519", "Simulation519", "Certificates519", "Captured519"]
                logs = "\n".join(z.read(n + ".log").decode() for n in names)
                reports = re.findall(r"'P519\.(\w+)' depends on axioms: \[([^\]]*)\]", logs)
                require(len({n for n, _ in reports}) == len(reports) and "sorryAx" not in logs,
                        "duplicate name or missing proof")
                for theorem, axioms in reports:
                    require(set(axioms.split(", ")) <= {"propext", "Classical.choice", "Quot.sound"},
                            theorem)
                captured = z.read("Captured519.lean").decode()
                generated = re.findall(r"^theorem (\w+)", captured, re.M)
                require(all(g in dict(reports) for g in generated), "missing reports")
                require(sum(g.startswith("reject") for g in generated) == 17, "controls")
                results[name] = dict(declarations=len(reports), generated=len(generated),
                                     witnesses=sum(g.startswith("witness") for g in generated))
                continue
            outer = name == "p519-outer"
            rows = z.read("events.log").decode().splitlines()
            raw = z.read("all.log").decode().splitlines()
            require(rows == [s for s in raw if s.startswith("GRAPH519 ")], "truncated records")
            counts = Counter(history(s, outer) for s in rows)
            marker = (b"Causality violation: Concurrent read and write accesses."
                      if outer else b"stale payload")
            for fault in ("no_acquire", "no_release"):
                require(marker in z.read(fault + ".log"), fault)
            results[name] = dict(executions=len(rows), histories=len(set(rows)),
                                 completions=dict(counts), mutations=challenge(rows, outer))
    require(results["p519-contract"]["witnesses"] ==
            results["p519-weak"]["histories"] + results["p519-outer"]["histories"],
            "witness count")
    return results


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--manifest", type=Path,
                        default=Path(__file__).with_name("P519-evidence.json"))
    args = parser.parse_args()
    print(json.dumps(audit(args.directory, json.loads(args.manifest.read_text())), indent=2))
