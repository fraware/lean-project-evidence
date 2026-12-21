"""Translate the observed binary frames to decimal records for the Lean checker."""
from array import array
from pathlib import Path
import sys


def main():
    if sys.byteorder != "little" or array("Q").itemsize != 8:
        raise ValueError("unexpected platform")
    xs = array("Q", Path("guest").read_bytes())
    rows = iter(array("Q", Path("groups.bin").read_bytes()))
    for start in range(0, len(xs), 8192):
        print(*xs[start:start+8192])
        for stage in range(2):
            if (next(rows), next(rows)) != (stage, 8192):
                raise ValueError("wrong stage or length")
            count = next(rows)
            print(count)
            for _ in range(count):
                key, n = next(rows), next(rows)
                print(key, *[next(rows) for _ in range(n)])
    if next(rows, None) is not None:
        raise ValueError("trailing rows")


if __name__ == "__main__":
    main()
