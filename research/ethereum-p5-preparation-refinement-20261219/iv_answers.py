"""Regenerate IV answers using OpenSSL 3.5+ with the KECCAK-256 digest."""
import hashlib
from pathlib import Path
import subprocess


def vectors():
    for n in [*range(51), 127, 128, 129, 255, 256, 257, 1024]:
        yield [int.from_bytes(hashlib.sha256(i.to_bytes(8, "little")).digest()[:8],
                              "little") for i in range(n)]
    for i in range(8):
        yield [0xff << (i * 8)]
    yield [0] * 16
    yield [2**64 - 1] * 32


def message(xs):
    return b"leanvm-v1" + b"".join(x.to_bytes(8, "little") for x in xs)


def digest(data):
    return subprocess.run(["openssl", "dgst", "-keccak-256", "-binary"], input=data,
                          stdout=subprocess.PIPE, check=True).stdout.hex()


def variants(xs):
    data = message(xs)
    yield data
    yield b"leanvm-v0" + data[9:]
    yield data[:-1] + b"\0"
    yield data[:9] + bytes(0 if i % 8 == 7 else b for i, b in enumerate(data[9:]))


if __name__ == "__main__":
    if digest(b"") != "c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470":
        raise RuntimeError("incorrect digest algorithm")
    answers = [" ".join(map(digest, variants(xs))) for xs in vectors()]
    Path(__file__).with_name("iv-answers.txt").write_text("\n".join(answers) + "\n")
