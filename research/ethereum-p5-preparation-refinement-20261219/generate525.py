"""Produce proof obligations, never target operations. Run in the research directory."""
from pathlib import Path
import hashlib
import re

PINS = {
    "fast": "23ad19d64cfc134b8fc9da91cd7065725d42fa214fd7ee4055cf78ff1fed21b8",
    "debug": "e7dd5734f175b8de2faa4c187d011dede2e7ec4a371816de3711c8f93208f7c0",
}
FUNCTIONS = [
    "get_or_try_init", "call", "drop", "initialize", "call_once_force",
    "get", "get_unchecked", "initialize::{closure#0}", "is_completed",
    "call_once_force::{closure#0}", "poison", "initialized", "is_completed", "poison",
]


def number(data):
    return int.from_bytes(data, "big")


def syntax():
    """Each % stands for one canonical decimal operand (0 through 99)."""
    rules = []
    constructors = []
    spellings = []
    for row in Path("forms525.txt").read_text().splitlines():
        name, form = row.split(" ", 1)
        if not re.fullmatch("m[A-Za-z0-9]+", name):
            raise ValueError(name)
        chunks = form.split("%")
        regex = re.compile(r"([0-9]{1,2})".join(map(re.escape, chunks)))
        rules.append((regex, name))
        params = ""
        # Leading 01 preserves leading zero bytes. Packed lines include
        # indentation and final LF. Each operand is printed by Lean.
        result = str(number(b"\x01        " + chunks[0].encode()))
        for i, chunk in enumerate(chunks[1:]):
            params += f" v{i}"
            data = chunk.encode()
            result = f"(decimal ({result}) v{i} * {256**len(data)} + {number(data)})"
        constructors.append(f"  | {name}" + (f" ({params.strip()} : Nat)" if params else ""))
        spellings.append(f"  | .{name}{params} => ({result}) * 256 + 10")
    Path("Syntax525.lean").write_text("\n".join([
        "import Proof524", "namespace P525", "inductive Line where", *constructors,
        "def decimal (acc n : Nat) : Nat :=",
        "  if n < 10 then acc * 256 + 48 + n",
        "  else acc * 65536 + (48 + n / 10) * 256 + 48 + n % 10",
        "def spell : Line → Nat", *spellings, "end P525", "",
    ]))
    return rules


def blocks(src):
    """Select by full method suffix and module, then scan contiguous blocks."""
    bodies = {}
    for part in src.split("\nfn ")[1:]:
        head, _, tail = part.partition("\n")
        key = (head.startswith("pinned::"), head.split("(", 1)[0].split(">::")[-1])
        bodies.setdefault(key, []).append(tail.split("\n}", 1)[0])
    for idx, name in enumerate(FUNCTIONS):
        body, = bodies[idx in (1, 2, 8, 10), name]
        text = body[body.index("    bb0: {"):]
        for j, block in enumerate(text.split("\n\n")):
            head, *lines, close = block.splitlines()
            if head not in (f"    bb{j}: {{", f"    bb{j} (cleanup): {{") or close != "    }":
                raise ValueError(block)
            if not lines or j >= 100:
                raise ValueError(head)
            yield idx * 100 + j, head, lines, close


def parse(line, rules):
    (name, args), = [(name, match.groups()) for regex, name in rules
                     if (match := regex.fullmatch(line.removeprefix("        ")))]
    return "." + name + "".join(" " + str(int(a)) for a in args)


def generate():
    rules = syntax()
    out = ["import Effects525", "namespace P525", "open P524",
           "set_option maxRecDepth 16384", "set_option maxHeartbeats 32000000"]
    for mode, pin in PINS.items():
        data = Path("evidence", mode + ".mir").read_bytes()
        if hashlib.sha256(data).hexdigest() != pin:
            raise ValueError("MIR digest")
        cases = []
        count = 0
        for pc, head, lines, close in blocks(data.decode("utf-8")):
            name = f"{mode}Block{pc}"
            raw = [number(b"\x01" + line.encode() + b"\n") for line in [head, *lines, close]]
            cleanup = 'true' if '(cleanup)' in head else 'false'
            source = ", ".join(parse(line, rules) for line in lines)
            out.append(f"def {name} : List Line := [{source}]")
            out.append(f"theorem {name}Bytes : Certified {mode}Code {pc} {cleanup} {name} {raw} := ⟨rfl,rfl⟩")
            out.append(f"#print axioms {name}Bytes")
            cases.append(f"  | {pc} => denote {pc} {name}")
            count += len(lines)
        out.extend([f"def {mode}Source : Code", *cases, "  | _ => [.reject]",
                    f"theorem {mode}Exact : {mode}Source = {mode}Code := by rfl",
                    f"#print axioms {mode}Exact"])
        print(mode, len(cases), count)
    out.append("end P525")
    Path("Bound525.lean").write_text("\n".join(out) + "\n")


if __name__ == "__main__":
    generate()
