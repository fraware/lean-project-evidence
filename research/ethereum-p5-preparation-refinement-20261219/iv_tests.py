"""Compare every IV word, full prepared output and independent digest answers."""
from hashlib import sha3_256
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

from differential import HERE, RUST, run
from iv_answers import message, vectors

MUTATIONS = {
    "tag": ("program.rs", "TAG_LAST: u64 = 0x31", "TAG_LAST: u64 = 0x30"),
    "truncate": ("program.rs", "keccak256_words(n + 2,", "keccak256_words(n + 1,"),
    "carry": ("program.rs", "(ext(k - 1) >> 56)",
              "(if k == 1 { ext(k - 1) >> 56 } else { 0 })"),
    "sha3": ("keccak.rs", "^= 1 << (8 * (tail % 8))", "^= 6 << (8 * (tail % 8))"),
}


def little_endian(words):
    return b"".join(int(x).to_bytes(8, "little") for x in words)


def main():
    src = Path(sys.argv[1]) / "formal/Bridge/rustc_vm/vm/src"
    corpus = list(vectors())
    if len(set(map(tuple, corpus))) != 68 or len(corpus) != 68:
        raise RuntimeError("corpus drift")
    tails = {len(message(xs)) % 136 for xs in corpus}
    if tails != set(range(1, 136, 8)):
        raise RuntimeError("missing rate residue")
    data = "".join(" ".join(map(str, xs)) + "\n" for xs in corpus)
    answers = (HERE / "iv-answers.txt").read_text().splitlines()
    model = run(["lake", "env", "lean", "--run", str(HERE / "IVVectors.lean")], data)
    expected = []
    for i, (xs, line, row) in enumerate(zip(corpus, model, answers, strict=True)):
        words, prepared = line.split("|")
        if little_endian(words.split()) != message(xs) + bytes(7):
            raise RuntimeError(f"IV word stream mismatch at {i}")
        digests = row.split() + [sha3_256(message(xs)).hexdigest()]
        if len(digests) != 5:
            raise RuntimeError("answer count")
        record = list(map(int, prepared.split()))
        if little_endian(record[:4]).hex() != digests[0] or record[4] != len(xs):
            raise RuntimeError(f"Lean header mismatch at {i}")
        expected.append((digests, record[4:]))
    print(f"IV stream and Lean reference: {len(expected)} cases, {len(tails)} tails")
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        local = shutil.copytree(src, base / "src")
        lib, exe = base / "libnative_vm.rlib", base / "probe"
        for col, label in enumerate(["original", *MUTATIONS]):
            for name in ("program.rs", "keccak.rs"):
                shutil.copyfile(src / name, local / name)
            if col:
                file, old, new = MUTATIONS[label]
                path = local / file
                source = path.read_text()
                if source.count(old) != 1:
                    raise RuntimeError(f"source drift for {label}")
                path.write_text(source.replace(old, new))
            subprocess.run([*RUST, "--crate-name=native_vm", "--crate-type=rlib",
                            local / "lib.rs", "-o", lib], check=True)
            subprocess.run([*RUST, HERE / "probe.rs", "--extern", f"native_vm={lib}",
                            "-o", exe], check=True)
            changed = 0
            for i, (line, (digests, body)) in enumerate(zip(run([exe], data), expected, strict=True)):
                record = list(map(int, line.split()))
                digest = little_endian(record[:4]).hex()
                if digest != digests[col] or record[4:] != body:
                    raise RuntimeError(f"unexpected {label} output at {i}")
                changed += digest != digests[0]
            print(f"{label}: {changed} differences / {len(expected)}")


if __name__ == "__main__":
    main()
