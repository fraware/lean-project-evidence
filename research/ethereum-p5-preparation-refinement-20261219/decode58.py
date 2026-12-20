"""Decode whole normal MIR blocks by exact instruction templates, independent of PC."""
import json
from pathlib import Path
import re
import sys

from caller import read_graph


def normalized(body):
    return tuple(re.sub(r"\bbb[0-9]+\b", "bb#", line.strip())
                 for line in body.strip().splitlines())


def main(root):
    templates = json.loads(Path(__file__).with_name("blocks.json").read_text())
    known = {normalized("\n".join(lines)): name for name, lines in templates.items()}
    if len(known) != len(templates):
        raise ValueError("ambiguous block dictionary")
    text = (root / "prepare.mir").read_text().split("fn prepare::", 1)[0]
    graph = read_graph(text)
    code = {}
    for pc, body in re.findall(r"^    bb(\d+): \{\n(.*?)^    \}", text, re.S | re.M):
        op = known.get(normalized(body))
        if not op or not re.fullmatch("[a-zA-Z]+", op):
            raise ValueError(f"unrecognized instructions in bb{pc}")
        code[int(pc)] = op
    if set(code) != set(graph) or set(code.values()) != set(templates):
        raise ValueError("incomplete coverage")
    lines = ["import BlockVM", "namespace P58", "def code : Nat → Op"]
    lines += [f"  | {pc} => .{op}" for pc, op in code.items()]
    lines += ["  | _ => .impossible", "end P58"]
    (root / "Program58.lean").write_text("\n".join(lines) + "\n")
    print("decoded", len(code), "normal blocks")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
