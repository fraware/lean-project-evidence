"""Recognize one rustc 1.100.1 MIR shape and instantiate a Lean functional model."""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
TEMPLATE = (HERE / "prepare.mir.in").read_text()
PARTS = re.split(r"@([A-Za-z]+)@", TEMPLATE)
SHAPE = re.compile("".join(
    re.escape(s) if i % 2 == 0 else rf"(?P<{s}>[0-9]+)"
    for i, s in enumerate(PARTS)
))


def extract(crate, out):
    """Compile the entire crate. Reject any unrecognized instruction or edge."""
    path = out / "native.mir"
    subprocess.run([
        "rustc", "+1.100.1", "--edition=2024", "--crate-name=native_vm",
        "--crate-type=rlib", "-C", "overflow-checks=no", "-C", "debug-assertions=no",
        f"--emit=mir={path.resolve()},link={out.resolve() / 'libnative_vm.rlib'}", "src/lib.rs"
    ], cwd=crate, check=True)
    mir = path.read_text()
    bodies = re.findall(r"^fn prepare(?:\(|::).*?^\}\n", mir, re.M | re.S)
    if len(bodies) != 6 or len(re.findall(r"^fn prepare(?:\(|::)", mir, re.M)) != 6:
        raise ValueError("unexpected body count")
    selected = "".join(bodies)
    (out / "prepare.mir").write_text(selected)
    match = SHAPE.fullmatch(selected)
    if match is None:
        raise ValueError("unsupported MIR shape")
    params = {k: int(v) for k, v in match.groupdict().items()}
    src = (crate / "src/program.rs").read_text()
    for name, ty, key in [("BLOCK_LOG", "usize", "blockLog"), ("PACKED", "u64", "width")]:
        value, = re.findall(rf"^(?:pub )?const {name}: {ty} = ([0-9]+);$", src, re.M)
        params[key] = int(value)
    if max(params["shift"], params["blockLog"]) >= 64 or not params["width"]:
        raise ValueError("unsupported chunk or shift")
    words = {"skipWord", "seed", "shift"}
    defs = [f"def {k} : {'UInt64' if k in words else 'Nat'} := {v}" for k, v in params.items()]
    (out / "MirData.lean").write_text("namespace MirData\n" + "\n".join(defs) + "\nend MirData\n")
    return params


def main(crate, root):
    root.mkdir(exist_ok=True)
    base = extract(crate, root)
    print("original", base)
    edits = {
        "shift": ("w << 16", "w << 15", 15),
        "skipWord": ("word != 0", "word != 1", 1),
        "seed": ("rev().fold(0", "rev().fold(1", 1),
        "tag": ("9 + 8 * n,", "8 + 8 * n,", 8),
        "xor": ("(w << 16) | p", "(w << 16) ^ p", None),
    }
    for key, (old, new, value) in edits.items():
        out = root / key
        out.mkdir()
        with tempfile.TemporaryDirectory() as temp:
            clone = Path(temp)
            shutil.copytree(crate / "src", clone / "src")
            src = clone / "src/program.rs"
            raw = src.read_text()
            if raw.count(old) != 1:
                raise ValueError(old)
            src.write_text(raw.replace(old, new))
            try:
                result = extract(clone, out)
            except ValueError as exc:
                if value is not None or str(exc) != "unsupported MIR shape":
                    raise
                print(key, "rejected by shape check")
                continue
            if value is None or result != (base | {key: value}) or result == base:
                raise ValueError(key)
            print(key, result)


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
