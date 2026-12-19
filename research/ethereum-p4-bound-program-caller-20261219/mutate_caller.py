#!/usr/bin/env python3
"""Deliberately remove the runtime caller program-identity check.

The result is used only in an isolated CI build *after* the positive library
has been built and exercised. The binding unit test must reject the mutant
specifically because a content-identical copy is now admitted.
"""
from pathlib import Path
import argparse

GUARD = """    if !same_guest_storage(caller, canonical) {
        return None;
    }
"""
MUTANT = """    if false {
        return None;
    }
"""


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--file", type=Path, required=True)
    args = p.parse_args()
    body = args.file.read_text()
    if body.count(GUARD) != 1:
        raise ValueError(f"expected exactly one caller guard, found {body.count(GUARD)}")
    args.file.write_text(body.replace(GUARD, MUTANT))
    print("MUTATED: deleted precise runtime program-identity guard")


if __name__ == "__main__":
    main()
