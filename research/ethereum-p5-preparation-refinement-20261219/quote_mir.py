"""Quote compiler output as data only. Lean independently renders typed witnesses."""
import json
from pathlib import Path
import re
import sys


def quote(path):
    raw = path.read_bytes().decode("ascii")
    bodies = re.findall(r"^fn prepare::.*?^\}\n", raw, re.M | re.S)
    if len(bodies) != 5 or not raw.endswith("".join(bodies)):
        raise ValueError(f"unexpected closure region in {path}")
    if re.search(r"[^\x20-\x7e\n]", "".join(bodies)):
        raise ValueError("unexpected control character")
    return json.dumps("".join(bodies).split("\n")[:-1], indent=2)


if __name__ == "__main__":
    root = Path(sys.argv[1])
    lines = ["namespace Printed"]
    for variant in ["original", "shift", "skipWord", "seed", "xor", "tag"]:
        folder = root if variant == "original" else root / variant
        lines.append(f"def {variant} : List String := {quote(folder / 'prepare.mir')}")
    lines.append("end Printed")
    (root / "Printed.lean").write_text("\n".join(lines) + "\n")
