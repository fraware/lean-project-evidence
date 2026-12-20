"""Compare the ordered and frequency-sorted entries of the pinned Rust loop and P51.collect."""
from pathlib import Path
import random
import subprocess
import sys
import tempfile

from differential import RUST, cases, run

HERE = Path(__file__).resolve().parent
MUTANTS = {
    "ties": ("members.sort_by_key", "members.reverse(); members.sort_by_key"),
    "zero": ("word != 0", "word != 1"),
    "offset": ("position as u64", "position as u64 + 1"),
    "prepend": (".push(position as u64)", ".insert(0, position as u64)"),
    "descending": ("members.into_iter().collect()", "members.into_iter().rev().collect()"),
}


def extract(src):
    start = "        let mut members = BTreeMap"
    stop = "        members.sort_by_key"
    if src.count(start) != 1 or src.count(stop) != 1 or src.index(start) >= src.index(stop):
        raise ValueError("pinned grouping region changed")
    end = src.index("\n", src.index(stop))
    return src[src.index(start):src.index(stop)], src[src.index(stop):end]


def corpus():
    yield from (xs for xs in cases() if len(xs) <= 8192)
    yield [0] * 8192
    yield [1] * 8192
    yield list(range(8192, 0, -1))
    rng = random.Random(510)
    for n in (1, 4, 17, 256, 8192):
        yield [rng.getrandbits(64) for _ in range(n)]
        yield [rng.randrange(64) for _ in range(n)]


def main():
    source = Path(sys.argv[1]) / "formal/Bridge/rustc_vm/vm/src/program.rs"
    loop, sort = extract(source.read_text())
    template = (HERE / "group_probe.rs.in").read_text()
    marker = "    // INSERT_PINNED_LOOP"
    sort_marker = "    // INSERT_PINNED_SORT"
    if template.count(marker) != 1 or template.count(sort_marker) != 1:
        raise ValueError("bad probe template")
    inputs = list(corpus())
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in inputs)
    expected = run(["lake", "env", "lean", "--run", str(HERE / "GroupVectors.lean")], data)
    if len(expected) != len(inputs) or expected[0] != "0|0":
        raise RuntimeError(f"invalid model output: {expected[:2]}")
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "probe.rs"
        exe = Path(tmp) / "probe"
        for label in ["original", *MUTANTS]:
            body = template.replace(marker, loop).replace(sort_marker, sort)
            if label != "original":
                old, new = MUTANTS[label]
                if body.count(old) != 1:
                    raise ValueError(label)
                body = body.replace(old, new)
            path.write_text(body)
            subprocess.run([*RUST, "-Dwarnings", path, "-o", exe], check=True)
            actual = run([exe], data)
            counts = [0, 0]
            for gold, candidate in zip(expected, actual, strict=True):
                x, y = gold.split("|")
                a, b = candidate.split("|")
                counts[0] += x != a
                counts[1] += y != b
            expected_change = [label not in ("original", "ties"), label != "original"]
            if list(map(bool, counts)) != expected_change:
                raise RuntimeError(f"{label}: unexpected differences {counts}")
            print(f"{label}: pre={counts[0]} post={counts[1]} differences / {len(inputs)} cases")


if __name__ == "__main__":
    main()
