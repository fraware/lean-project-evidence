"""Compare every prepared word with Lean and check five isolated Rust mutations."""
import itertools
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
RUST = ["rustc", "+1.100.1", "--edition=2024", "-O"]
MUTANTS = {
    "iv": ("TAG_LAST: u64 = 0x31", "TAG_LAST: u64 = 0x30"),
    "zero": ("word != 0", "word != 1"),
    "ties": ("members.sort_by_key", "members.reverse(); members.sort_by_key"),
    "packing": ("four.iter().rev()", "four.iter()"),
    "chunk": ("bytecode.chunks(1 << BLOCK_LOG)", "bytecode.chunks(8191)"),
}


def cases():
    for n in range(5):
        yield from itertools.product((0, 1, 2), repeat=n)
    for n in (5, 15, 16, 17, 32, 33, 34, 8191, 8192, 8193):
        yield [(0, 1, 2**64 - 1, 2**63, 1, 2**63, 2**64 - 1)[i % 7]
               for i in range(n)]


def run(cmd, data):
    return subprocess.run(cmd, input=data, text=True, capture_output=False,
                          stdout=subprocess.PIPE, check=True, timeout=300).stdout.splitlines()


def main():
    src = Path(sys.argv[1]).resolve() / "formal/Bridge/rustc_vm/vm/src"
    vectors = list(cases())
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in vectors)
    expected = run(["lake", "env", "lean", "--run", str(HERE / "ModelVectors.lean")], data)
    if len(expected) != len(vectors):
        raise ValueError(f"unexpected Lean output: {expected[:2]}")
    for xs, line in zip(vectors, expected, strict=True):
        words = list(map(int, line.split()))
        if len(words) < 5 or words[4] != len(xs):
            raise ValueError("invalid prepared header")
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        local = shutil.copytree(src, base / "src")
        path = local / "program.rs"
        original = path.read_text()
        lib = base / "libnative_vm.rlib"
        exe = base / "probe"
        for label in ["original", *MUTANTS]:
            if label != "original":
                old, new = MUTANTS[label]
                if original.count(old) != 1:
                    raise ValueError(f"mutation anchor drift: {label}")
                path.write_text(original.replace(old, new))
            subprocess.run([*RUST, "--crate-name=native_vm", "--crate-type=rlib",
                            local / "lib.rs", "-o", lib], check=True)
            subprocess.run([*RUST, HERE / "probe.rs", "--extern", f"native_vm={lib}",
                            "-o", exe], check=True)
            actual = run([exe], data)
            mismatches = [i for i, (x, y) in enumerate(zip(expected, actual, strict=True))
                          if x != y]
            if bool(mismatches) != (label != "original"):
                raise RuntimeError(f"{label}: unexpected differences {mismatches[:5]}")
            print(f"{label}: {len(mismatches)} differences / {len(vectors)} vectors")


if __name__ == "__main__":
    main()
