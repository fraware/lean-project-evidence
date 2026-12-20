"""Link the rlib co-emitted with each MIR file and compare full output records."""
from hashlib import sha256
from pathlib import Path
import subprocess
import sys

from differential import HERE, RUST, cases, run


def tail(xs, edit):
    out = [len(xs)]
    for start in range(0, len(xs), 8192):
        chunk = xs[start:start + 8192]
        keys = sorted(set(chunk) - {int(edit == "skipWord")})
        out.append(len(keys))
        for key in sorted(keys, key=chunk.count):
            offsets = [i for i, v in enumerate(chunk) if v == key]
            out.extend([key, len(offsets)])
            for j in range(0, len(offsets), 4):
                lane = offsets[j:j + 4]
                shift = 15 if edit == "shift" else 16
                acc = int(edit == "seed") << (shift * len(lane))
                for i, pos in enumerate(lane):
                    if edit == 'xor':
                        acc ^= pos << (shift * i)
                    else:
                        acc |= pos << (shift * i)
                out.append(acc % (2**64))
    return out


def main(root):
    corpus = list(cases())
    if len(corpus) != 131 or len(set(map(tuple, corpus))) != 131:
        raise ValueError("corpus drift")
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in corpus)
    reference = run(["lake", "env", "lean", "--run", str(HERE / "ModelVectors.lean")], data)
    if len(reference) != len(corpus):
        raise ValueError("record count")
    for xs, line in zip(corpus, reference, strict=True):
        if int(line.split()[4]) != len(xs):
            raise ValueError("invalid length")
    (root / "expected.txt").write_text("\n".join(reference) + "\n")
    for name in [".", "shift", "skipWord", "tag", "seed", "xor"]:
        folder = root / name
        lib = folder / "libnative_vm.rlib"
        exe = folder / "probe"
        subprocess.run([*RUST, HERE / "probe.rs", "--extern", f"native_vm={lib}",
                        "-o", exe], check=True)
        actual = run([exe], data)
        different = []
        for i, (row, expected) in enumerate(zip(actual, reference, strict=True)):
            if list(map(int, row.split()[4:])) != tail(corpus[i], name):
                raise ValueError(f"independent tail mismatch {name} case {i}")
            if row != expected:
                different.append(i)
        (folder / "actual.txt").write_text("\n".join(actual) + "\n")
        print(name, "rlib", sha256(lib.read_bytes()).hexdigest(),
              "probe", sha256(exe.read_bytes()).hexdigest(), "differences", len(different))
        if bool(different) != (name not in {".", "xor"}):
            raise ValueError(f"unexpected comparison for {name}")


if __name__ == "__main__":
    main(Path(sys.argv[1]))
