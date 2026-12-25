"""Independent byte, CFG and certificate checks. Run in the evidence directory."""
import ast
import hashlib
from pathlib import Path
import re


def require(ok, message):
    if not ok:
        raise ValueError(message)


# Fixed source identities for the scalar replay, in PC namespace order.
METHODS = [
    ("replay", 68, "get_or_try_init"), ("futex", 72, "call"),
    ("futex", 57, "drop"), ("replay", 68, "initialize"),
    ("replay", 43, "call_once_force"), ("replay", 68, "get"),
    ("replay", 68, "get_unchecked"), ("replay", 68, "initialize::{closure#0}"),
    ("futex", 72, "is_completed"), ("replay", 43, "call_once_force::{closure#0}"),
    ("futex", 40, "poison"), ("replay", 68, "initialized"),
    ("replay", 43, "is_completed"), ("replay", 41, "poison"),
]


def unpack(value):
    data = value.to_bytes((value.bit_length() + 7) // 8, "big")
    require(data[0] == 1, "missing prefix")
    return data[1:]


def audit(mode, bound, forms):
    raw = Path(mode + ".mir").read_bytes()
    text = raw.decode()
    bodies = re.findall(r"^fn (.*?)\n(.*?)^}", text, re.S | re.M)
    refs = {key: (pc, flag, packed) for key, pc, flag, packed in re.findall(
        rf"^theorem ({mode}Block\d+)Bytes : Certified {mode}Code (\d+) (true|false) \1 (\[.*\]) := ⟨rfl,rfl⟩$",
        bound, re.M)}
    trees = dict(re.findall(rf"^def ({mode}Block\d+) : List Line := \[(.*)\]$", bound, re.M))
    slots = re.findall(rf"^  \| (\d+) => denote (\d+) ({mode}Block\d+)$", bound, re.M)
    expected = []
    total = branches = cleanups = 0
    used = set()
    for idx, (module, line, method) in enumerate(METHODS):
        body, = [b for head, b in bodies if f"src/{module}.rs:{line}:" in head
                 and f">::{method}(" in head]
        blocks = re.findall(r"^    bb(\d+)( \(cleanup\))?: \{\n(.*?)^    }", body, re.S | re.M)
        require(len(blocks) == body.count("\n    bb") > 0, method)
        labels = {n: bool(cleanup) for n, cleanup, _ in blocks}
        for n, cleanup, data in blocks:
            slot = str(100 * idx + int(n))
            name = mode + "Block" + slot
            expected.append((slot, slot, name))
            pc, flag, packed = refs[name]
            require(pc == slot and flag == str(bool(cleanup)).lower(), name)
            exact = "    bb" + n + cleanup + ": {\n" + data + "    }\n"
            require(exact in body, name + " header")
            require(b"".join(map(unpack, ast.literal_eval(packed))) == exact.encode(), name)
            rendered = []
            for stmt in trees[name].split(", "):
                key, *operands = stmt[1:].split()
                used.add(key)
                it = iter(operands)
                rendered.append("        " + re.sub("%", lambda _: next(it), forms[key]) + "\n")
                require(next(it, None) is None, stmt)
            require("".join(rendered) == data, name + " spelling")
            total += len(rendered)
            for match in re.finditer(r"bb(\d+)", data):
                is_unwind = data[:match.start()].endswith("unwind: ")
                require(labels[match[1]] == (bool(cleanup) or is_unwind), name + " target")
                branches += 1
                cleanups += int(is_unwind)
    require(expected == slots and len(refs) == len(trees) == len(slots), mode)
    print("PASS 525", mode, len(slots), "blocks", total, "lines", branches,
          "local targets", cleanups, "explicit unwind targets", hashlib.sha256(raw).hexdigest())
    return used


if __name__ == "__main__":
    table = Path("forms525.txt").read_text().splitlines()
    forms = dict(s.split(" ", 1) for s in table)
    bound = Path("Bound525.lean").read_text()
    used = audit("fast", bound, forms) | audit("debug", bound, forms)
    require(len(used) == len(forms) == len(table) == 122, "coverage")
