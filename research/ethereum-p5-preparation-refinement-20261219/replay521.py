"""Cross-check a one-word RMW graph by explicit transitive closure."""
import json
from pathlib import Path
import sys
import zipfile


def require(test, label):
    if not test:
        raise ValueError(label)


def recover(path):
    histories, runs = [], {}
    with zipfile.ZipFile(path) as z:
        for name in sorted(z.namelist()):
            if name.endswith(".log"):
                rows = [json.loads(s[9:]) for s in z.read(name).decode().splitlines()
                        if s.startswith("EVENT520 ")]
                if rows not in histories:
                    histories.append(rows)
                runs[name] = histories.index(rows)
    return dict(histories=histories, runs=runs)


def graph(rows):
    events = []
    for i, (op, tid, src, seen, want, dst, wid, order, fail) in enumerate(rows):
        if op in (4,5,6):
            continue
        write = op in (2,3,7)
        require(op in (0,1,2,3,7) and wid == (src+1 if write else 0), "ordinal")
        acq = (fail if op == 1 else order) == 1
        events.append((i,tid,src,write,acq,order == 2,seen,dst))
    return events


def oracle(events):
    # Independent closure. Use the actual write indices to find release heads.
    writes = {0: (3, None)}
    for i, (_, _, src, write, _, _, _, dst) in enumerate(events):
        if write:
            if src+1 in writes:
                return False
            writes[src+1] = (dst, i)
    reach = [set() for _ in events]
    for j,(tick,tid,src,write,acq,rel,seen,dst) in enumerate(events):
        if src not in writes or writes[src][0] != seen:
            return False
        if (seen == 0 and not acq) or (write and dst == 0 and not rel):
            return False
        for i,x in enumerate(events):
            if x[1] == tid and x[0] < tick:
                reach[i].add(j)
        if acq:
            for k in range(1,src+1):
                i = writes[k][1]
                if events[i][5]:
                    reach[i].add(j)
    for k in range(len(events)):
        for targets in reach:
            if k in targets:
                targets.update(reach[k])
    for i, targets in enumerate(reach):
        if i in targets:
            return False
        a, aw = events[i][2:4]
        for j in targets:
            b, bw = events[j][2:4]
            if a > b or (aw and a+1 > b) or (bw and a >= b+1):
                return False
            if aw and bw and a+1 >= b+1:
                return False
    return True


def quote(event):
    return "⟨" + ",".join(str(x).lower() for x in event) + "⟩"


def main():
    data = json.loads(Path(__file__).with_name("rows521.json").read_text())
    if len(sys.argv) > 1:
        require(recover(sys.argv[1]) == data, "P5.20 extraction mismatch")
    print("import Graph521\nnamespace P521\nset_option maxRecDepth 8192")
    print("set_option maxHeartbeats 8000000")
    totals = [0,0,0]
    for n, rows in enumerate(data["histories"]):
        events = graph(rows)
        require(oracle(events), "original graph")
        count = list(data["runs"].values()).count(n)
        print(f"def g{n} : List Event := [" + ",".join(map(quote,events)) + "]")
        print(f"theorem original{n} : valid g{n} = true ∧ locked g{n} = true ∧ noReset g{n} = true ∧ protocol g{n} = true := by decide +kernel")
        print(f"#print axioms original{n}")
        values = [3]
        tests = []
        positives = []
        for i, e in enumerate(events):
            src, write, seen = e[2], e[3], e[6]
            for k in range(src):
                if values[k] != seen:
                    continue
                if write:
                    require(k+1 != rows[e[0]][6], "RMW ordinal")
                    totals[2] += count
                    continue
                trial = events.copy()
                trial[i] = (*e[:2],k,*e[3:])
                answer = oracle(trial)
                if answer:
                    positives.append((i,k))
                totals[int(answer)] += count
                tests.append(f"({i},{k},{str(answer).lower()})")
            if write:
                values.append(e[7])
        require(len(positives) == 2, "unexpected projected alternatives")
        for i,k in positives:
            print(f"theorem older{n}_{k} : valid (g{n}.modify {i} (fun e => {{ e with src := {k} }})) = true := by decide +kernel")
            print(f"#print axioms older{n}_{k}")
            print(f"theorem serialized{n}_{k} : locked (g{n}.modify {i} (fun e => {{ e with src := {k} }})) = false := by decide +kernel")
            print(f"#print axioms serialized{n}_{k}")
            print(f"theorem regression{n}_{k} : valid (g{n}.modify {i+1} (fun e => {{ e with src := {k} }})) = false := by decide +kernel")
            print(f"#print axioms regression{n}_{k}")
        print(f"def cases{n} : List (Nat × Nat × Bool) := [" + ",".join(tests) + "]")
        print(f"def matches{n} := cases{n}.all fun (i,k,b) =>")
        print(f"  let g := g{n}.modify i fun e => {{ e with src := k }}")
        print("  !locked g && ((valid g && protocol g) == b)")
        print(f'#eval if matches{n} then "PASS 521 oracle {n}" else "FAIL"')
    print("end P521")
    print("Rejected reads, admissible reads, RMW predecessor violations:",totals,file=sys.stderr)


if __name__ == "__main__":
    main()
