"""Exercise each normal instruction deletion against the complete decoder."""
from contextlib import redirect_stdout
import io
from pathlib import Path
import re
import sys
import tempfile

from decode58 import main as decode


def check(source):
    raw = source.read_text().split("fn prepare::", 1)[0]
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        path = root / "prepare.mir"
        path.write_text(raw)
        decode(root)
        counts = {}
        for match in re.finditer(r"^    bb(\d+): \{\n(.*?)^    \}", raw, re.S | re.M):
            for line in re.finditer(r"^        [^\n]+\n", match[2], re.M):
                start, stop = (match.start(2) + n for n in line.span())
                path.write_text(raw[:start] + raw[stop:])
                try:
                    with redirect_stdout(io.StringIO()):
                        decode(root)
                except ValueError as exc:
                    reason = str(exc).split(" in bb")[0]
                    if reason.startswith("unknown terminator"):
                        reason = "unknown terminator"
                    counts[reason] = counts.get(reason, 0) + 1
                else:
                    raise AssertionError(f"accepted bb{match[1]} deletion {line[0]}")
        if counts != {"unrecognized instructions": 46, "unknown terminator": 28,
                      "empty block": 13, "incomplete coverage": 3}:
            raise AssertionError(counts)
        print(counts)


if __name__ == "__main__":
    check(Path(sys.argv[1]))
