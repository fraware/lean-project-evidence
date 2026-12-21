"""Decode the entire captured serialization against the input at allocation."""
from array import array
from hashlib import sha256
from pathlib import Path
import sys


def require(ok, label):
    if not ok:
        raise ValueError(label)


def decode(xs, data):
    require(len(data) >= 5 and data[4] == len(xs), "header")
    cursor, groups, positions, blocks = 5, 0, 0, 0
    for start in range(0, len(xs), 8192):
        chunk = xs[start:start+8192]
        seen = bytearray(len(chunk))
        keys = set()
        last = (0, 0)
        require(cursor < len(data), "missing block")
        size = data[cursor]
        cursor += 1
        require(size <= len(chunk), "group count")
        for _ in range(size):
            require(cursor + 2 <= len(data), "missing group")
            key, n = data[cursor:cursor+2]
            cursor += 2
            require(key and key not in keys, "key")
            require(0 < n <= len(chunk) and (n, key) > last, "stable order")
            keys.add(key)
            last = (n, key)
            prev = -1
            for i in range(n):
                if i % 4 == 0:
                    require(cursor < len(data), "missing lane")
                    packed = data[cursor]
                    cursor += 1
                offset = packed & 65535
                packed >>= 16
                require(prev < offset < len(chunk), "offset")
                require(not seen[offset] and chunk[offset] == key, "membership")
                seen[offset] = 1
                prev = offset
            require(packed == 0, "padding")
            positions += n
        require(all(bool(x) == bool(mark) for x, mark in zip(chunk, seen, strict=True)), "coverage")
        blocks += 1
        groups += size
    require(cursor == len(data), "trailing data")
    return blocks, groups, positions


def main():
    require(sys.byteorder == "little" and array("Q").itemsize == 8, "platform")
    data = Path("allocated").read_bytes()
    require(data == Path("fixtures/actual-guest.prepared.u64le").read_bytes(), "reference")
    raw = Path("guest").read_bytes()
    xs, words = array("Q", raw), array("Q", data)
    print("input sha256", sha256(raw).hexdigest(), "prepared sha256", sha256(data).hexdigest())
    print("decoded blocks groups positions", *decode(xs, words))
    require(len(xs) == 8388608 and len(words) == 1021460, "guest size")
    # Change actual payload words, bypassing the reference comparison.
    first = next(i for i in range(5, len(words)) if words[i])
    for i, mask in [(4, 1), (first+1, words[first+1]), (first+2, words[first+2]),
                    (first+3, 65535)]:
        words[i] ^= mask
        try:
            decode(xs, words)
        except ValueError as exc:
            print("rejected payload edit", i, str(exc))
        else:
            raise RuntimeError("missed edit")
        finally:
            words[i] ^= mask


if __name__ == "__main__":
    main()
