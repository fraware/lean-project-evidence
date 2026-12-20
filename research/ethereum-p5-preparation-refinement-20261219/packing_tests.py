"""Cross-check full Rust prepare against both Lean models and arithmetic serialization."""
from collections import defaultdict
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from differential import HERE, RUST, cases, run

MUTATIONS = {
    "order": ("four.iter().rev()", "four.iter()"),
    "shift": ("(w << 16) | p", "(w << 15) | p"),
    "width": ("at.chunks(PACKED as usize)", "at.chunks(3)"),
    "count": ("[word, at.len() as u64]", "[word, at.len() as u64 + 1]"),
    "boundary": ("bytecode.chunks(1 << BLOCK_LOG)", "bytecode.chunks(8191)"),
}


def corpus():
    yield from cases()
    for n in range(1, 18):
        yield [7] * n
    for n in (8191, 8192, 8193, 16383, 16384, 16385):
        yield [0] * n
        yield [1] * n
        yield [2**64 - 1 if i % 8192 in (0, 1, 4095, 8189, 8190, 8191)
               else 0 for i in range(n)]
    yield list(range(257, 0, -1))


def body(xs, fault="original"):
    """Emit the count and body. IV correctness is outside this arithmetic oracle."""
    yield len(xs)
    size = 8191 if fault == "boundary" else 8192
    width = 3 if fault == "width" else 4
    for start in range(0, len(xs), size):
        groups = defaultdict(list)
        for pos, k in enumerate(xs[start:start + size]):
            if k:
                groups[k].append(pos)
        yield len(groups)
        for k, ps in sorted(groups.items(), key=lambda item: (len(item[1]), item[0])):
            yield k
            yield len(ps) + int(fault == "count")
            for i in range(0, len(ps), width):
                lanes = ps[i:i + width]
                if fault == "order":
                    lanes.reverse()
                step = 15 if fault == "shift" else 16
                yield sum(p * 2 ** (step * j) for j, p in enumerate(lanes))


def recover(words):
    """Reject extra data, impossible offsets, reused slots and nonzero padding."""
    it = iter(words)
    length = next(it)
    xs = [0] * length
    for start in range(0, length, 8192):
        for _ in range(next(it)):
            key, n = next(it), next(it)
            if not key or not 1 <= n <= 8192:
                raise ValueError("invalid group")
            prev = -1
            for i in range(0, n, 4):
                packed = next(it)
                for _ in range(min(n-i, 4)):
                    packed, pos = divmod(packed, 65536)
                    if not prev < pos < min(8192, length-start) or xs[start+pos]:
                        raise ValueError("invalid position")
                    xs[start+pos] = key
                    prev = pos
                if packed:
                    raise ValueError("nonzero high bits")
    if next(it, None) is not None:
        raise ValueError("unused data")
    return xs


def main():
    src = Path(sys.argv[1]) / "formal/Bridge/rustc_vm/vm/src"
    vectors = list(map(list, corpus()))
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in vectors)
    lean = run(["lake", "env", "lean", "--run", str(HERE / "PackingVectors.lean")], data)
    expected = [list(map(int, line.split())) for line in lean]
    for xs, words in zip(vectors, expected, strict=True):
        if words[4:] != list(body(xs)) or recover(words[4:]) != xs:
            raise RuntimeError("arithmetic oracle or roundtrip failed")
    print(f"Lean/reference/oracle/roundtrip: {len(vectors)}")
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        local = shutil.copytree(src, base / "src")
        path = local / "program.rs"
        original = path.read_text()
        lib, exe = base / "libnative_vm.rlib", base / "probe"
        for label in ["original", *MUTATIONS]:
            if label != "original":
                old, new = MUTATIONS[label]
                if original.count(old) != 1:
                    raise ValueError(f"source drift: {label}")
                path.write_text(original.replace(old, new))
            subprocess.run([*RUST, "--crate-name=native_vm", "--crate-type=rlib",
                            local / "lib.rs", "-o", lib], check=True)
            subprocess.run([*RUST, HERE / "probe.rs", "--extern", f"native_vm={lib}",
                            "-o", exe], check=True)
            actual = run([exe], data)
            count = 0
            for i, (xs, gold, line) in enumerate(zip(vectors, expected, actual, strict=True)):
                observed = list(map(int, line.split()))
                if observed != gold[:4] + list(body(xs, label)):
                    raise RuntimeError(f"unexpected result for {label} at {i}")
                count += observed != gold
            if (label == "original") != (count == 0):
                raise RuntimeError(label)
            print(f"{label}: {count} differences / {len(vectors)}")


if __name__ == "__main__":
    main()
