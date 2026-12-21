"""Cross-check all six payload branches with the pinned library and executable Lean."""
from collections import Counter
from itertools import product
from pathlib import Path
import subprocess
import sys

from differential import HERE, RUST, run


def main(root):
    # Every byte, both sides of important word boundaries, and maximum u64.
    domain = sorted(set(range(256)) | {2**64 - 1} |
                    {2**k + d for k in (16, 32, 63) for d in (-1, 0, 1)})
    pairs = list(product(domain, repeat=2))
    data = "".join(f"{a} {b}\n" for a, b in pairs)
    lean = run(["lake", "env", "lean", "--run", str(HERE / "Pairs59.lean")], data)
    actual = run([root / "probe"], data)
    # Reuse the exact assertion branches of the Kani harness with concrete arguments.
    harness = (HERE / "whole.rs.in").read_text()
    start = harness.index("    let body =")
    stop = harness.index("    kani::cover!", start)
    check = "fn check(a: u64, b: u64, out: &[u64]) {\n" + harness[start:stop] + "}\n"
    driver = (HERE / "probe.rs").read_text()
    anchor = "        let prepared = native_vm::prepare(&words);"
    if driver.count(anchor) != 1:
        raise ValueError("unexpected driver")
    src = root / "pairs.rs"
    src.write_text(check + driver.replace(anchor, anchor +
                   "\n        check(words[0], words[1], &prepared);"))
    exe = root / "pairs"
    subprocess.run([*RUST, src, "--extern", f"native_vm={root / 'libnative_vm.rlib'}",
                    "-o", exe], check=True)
    again = run([exe], data)
    counts = Counter()
    for (a, b), expected, record, second in zip(pairs, lean, actual, again, strict=True):
        if record != second or record.split()[4:] != ["2", *expected.split()]:
            raise ValueError(f"mismatch at {(a, b)}")
        counts["zero" if not (a or b) else "left_zero" if not a else "right_zero"
               if not b else "same" if a == b else "ascending" if a < b else "descending"] += 1
    if len(counts) != 6 or len(pairs) != 70756:
        raise ValueError(counts)
    print("two-word records", len(pairs), dict(counts))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
