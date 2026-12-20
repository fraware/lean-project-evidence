"""Check the exact sort call and ordered-map scan against a lexicographic oracle."""
from itertools import product
from pathlib import Path
import subprocess
import sys
import tempfile

from differential import RUST, run
from group_tests import HERE, extract


def blocks():
    # All multiplicity profiles on up to six keys, including high-bit values.
    keys = [1, 2, 65535, 2**63 - 1, 2**63, 2**64 - 1]
    for width in range(7):
        for profile in product(range(1, 4), repeat=width):
            yield [keys[i] for j in range(3) for i in reversed(range(width))
                   if profile[i] > j]
    for width in (19, 20, 21, 31, 32, 33, 63, 64, 65, 127, 128, 129, 1024, 4096, 8192):
        yield list(range(width, 0, -1))
        yield [0 if i % 13 == 0 else (i * 37) % width + 1 for i in range(8192)]


def encode(rows):
    words = [len(rows)]
    for k, ps in rows:
        words.extend((k, len(ps)))
        words.extend(ps)
    return " ".join(map(str, words))


def oracle(xs):
    positions = {}
    for i, x in enumerate(xs):
        if x:
            positions.setdefault(x, []).append(i)
    ordered = sorted(positions.items())
    by_count = sorted(positions.items(), key=lambda p: (len(p[1]), p[0]))
    return encode(ordered) + "|" + encode(by_count)


def main():
    source = Path(sys.argv[1]) / "formal/Bridge/rustc_vm/vm/src/program.rs"
    loop, sort = extract(source.read_text())
    if sort.strip() != "members.sort_by_key(|(_, at)| at.len());":
        raise RuntimeError("unexpected upstream sort call")
    inputs = list(blocks())
    if len(inputs) != 1123 or max(map(len, inputs)) != 8192:
        raise RuntimeError("corpus drift")
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in inputs)
    gold = [oracle(xs) for xs in inputs]
    lean = run(["lake", "env", "lean", "--run", str(HERE / "GroupVectors.lean")], data)
    if lean != gold:
        raise RuntimeError("Lean and oracle differ")
    template = (HERE / "group_probe.rs.in").read_text()
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "probe.rs"
        exe = Path(tmp) / "probe"
        for label, call in [
            ("original", sort),
            ("reverse_ties", "members.reverse(); " + sort),
            ("reverse_frequency", sort.replace("at.len()", "std::cmp::Reverse(at.len())")),
        ]:
            path.write_text(template.replace("// INSERT_PINNED_LOOP", loop)
                            .replace("// INSERT_PINNED_SORT", call))
            subprocess.run([*RUST, "-Dwarnings", path, "-o", exe], check=True)
            out = run([exe], data)
            changed = 0
            for i, (x, y) in enumerate(zip(gold, out, strict=True)):
                if x.partition("|")[0] != y.partition("|")[0]:
                    raise RuntimeError(f"pre-sort mismatch {label} {i}")
                changed += x != y
            print(f"{label}: {changed} differences / {len(inputs)}")
            if (label == "original") != (changed == 0):
                raise RuntimeError(label)


if __name__ == "__main__":
    main()
