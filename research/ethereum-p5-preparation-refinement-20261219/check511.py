"""Audit every group of the observed native preparation in a separate process."""
from array import array
from collections import defaultdict
from hashlib import sha256
from pathlib import Path
import sys


def main():
    if sys.byteorder != "little" or array("Q").itemsize != 8:
        raise ValueError("unexpected platform")
    xs = array("Q", Path("guest").read_bytes())
    proof = Path("groups.bin").read_bytes()
    rows = iter(array("Q", proof))
    totals = [0, 0, 0]
    for start in range(0, len(xs), 8192):
        chunk = xs[start:start+8192]
        by_key = defaultdict(list)
        for i, word in enumerate(chunk):
            if word:
                by_key[word].append(i)
        for stage in range(2):
            keys = sorted(by_key) if not stage else sorted(by_key, key=lambda k: (len(by_key[k]), k))
            if [next(rows) for _ in range(3)] != [stage, len(chunk), len(keys)]:
                raise ValueError(f"stage header at {start}")
            for key in keys:
                if [next(rows), next(rows)] != [key, len(by_key[key])]:
                    raise ValueError(f"key or count at {start}")
                if any(next(rows) != pos for pos in by_key[key]):
                    raise ValueError(f"offset at {start}")
        totals[0] += 1
        totals[1] += len(by_key)
        totals[2] += sum(map(len, by_key.values()))
    if next(rows, None) is not None or totals != [1024, 161100, 2419497]:
        raise ValueError(totals)
    print("both collection stages", totals, sha256(proof).hexdigest())


if __name__ == "__main__":
    main()
