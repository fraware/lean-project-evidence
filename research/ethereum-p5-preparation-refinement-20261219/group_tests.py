"""Compare the ordered, pre-sort entries of the pinned Rust loop and P51.collect."""
from pathlib import Path
import random
import subprocess
import sys
import tempfile

from differential import RUST, cases, run

HERE = Path(__file__).resolve().parent
MUTANTS = {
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
    return src[src.index(start):src.index(stop)]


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
    loop = extract(source.read_text())
    template = (HERE / "group_probe.rs.in").read_text()
    marker = "    // INSERT_PINNED_LOOP"
    if template.count(marker) != 1:
        raise ValueError("bad probe template")
    inputs = list(corpus())
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in inputs)
    expected = run(["lake", "env", "lean", "--run", str(HERE / "GroupVectors.lean")], data)
    if len(expected) != len(inputs) or expected[0] != "0":
        raise RuntimeError(f"invalid model output: {expected[:2]}")
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "probe.rs"
        exe = Path(tmp) / "probe"
        for label in ["original", *MUTANTS]:
            body = loop
            if label != "original":
                old, new = MUTANTS[label]
                if body.count(old) != 1:
                    raise ValueError(label)
                body = body.replace(old, new)
            path.write_text(template.replace(marker, body))
            subprocess.run([*RUST, path, "-o", exe], check=True)
            actual = run([exe], data)
            changed = [i for i, pair in enumerate(zip(expected, actual, strict=True))
                       if pair[0] != pair[1]]
            if bool(changed) != (label != "original"):
                raise RuntimeError(f"{label}: unexpected differences {changed[:5]}")
            print(f"{label}: {len(changed)} differences / {len(inputs)} cases")


if __name__ == "__main__":
    main()
