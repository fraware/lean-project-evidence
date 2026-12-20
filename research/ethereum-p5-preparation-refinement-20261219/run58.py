"""Check both pre-return timing and complete output for each co-emitted Rust case."""
from pathlib import Path
import sys

from differential import HERE, cases, run


def steps(xs):
    # Six entry blocks, three return blocks. Each nonempty chunk traverses
    # eight setup, ten sort and four exit blocks, plus row and entry loops.
    count = 9
    for start in range(0, len(xs), 8192):
        words = [x for x in xs[start:start + 8192] if x]
        count += 22 + 6 * len(words) + 9 * len(set(words))
    return count


def main(root):
    corpus = list(cases())
    data = "".join(" ".join(map(str, [steps(xs), *xs])) + "\n" for xs in corpus)
    actual = run(["lake", "env", "lean", "--run", str(HERE / "Run58.lean")], data)
    rust = (root / "actual.txt").read_text().splitlines()
    model = (root / "expected.txt").read_text().splitlines()
    if len(corpus) != 131 or len(actual) != len(corpus) or actual != rust or actual != model:
        raise ValueError("execution mismatch")
    (root / "block-output.txt").write_text("\n".join(actual) + "\n")
    print("checked returns", len(actual), "modeled block visits", sum(map(steps, corpus)))


if __name__ == "__main__":
    main(Path(sys.argv[1]))
