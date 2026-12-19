#!/usr/bin/env python3
"""Produce deliberately invalid variants of P3's Lean preparation obligations.

Mutation 1 deletes the digest-equality obligation while keeping all other
certificate fields, to test that body-only evidence cannot certify the IV.
Mutation 2 changes the Rust-style packing fold to omit reverse traversal;
the exact universal correspondence theorem must then fail.
"""
from pathlib import Path
import sys


def main() -> None:
    if len(sys.argv) != 3:
        raise SystemExit("usage: mutate_preparation_facts.py SOURCE OUT_DIR")
    source = Path(sys.argv[1]).read_text(encoding="utf-8")
    target = Path(sys.argv[2])
    target.mkdir(parents=True, exist_ok=True)

    digest = source
    replacements = (
        ("  digest_eq : digest = (fiatShamirIv raw.toArray).toList\n", ""),
        ("  rcases h with ⟨digest, body, hLayout, hIV, hBody⟩\n",
         "  rcases h with ⟨digest, body, hLayout, hBody⟩\n"),
        ("  rw [hIV, hBody] at hLayout\n", "  rw [hBody] at hLayout\n"),
    )
    for before, after in replacements:
        if digest.count(before) != 1:
            raise ValueError(f"unexpected certificate proof structure: {before!r}")
        digest = digest.replace(before, after)
    digest = digest.replace("namespace P3Preparation", "namespace P3NoDigest", 1)
    digest = digest.replace("P3Preparation.", "P3NoDigest.")
    (target / "P3NoDigest.lean").write_text(digest, encoding="utf-8")

    packing = source
    before = "  positions.reverse.foldl\n"
    after = "  positions.foldl\n"
    if packing.count(before) != 1:
        raise ValueError("unexpected fold source structure")
    packing = packing.replace(before, after)
    packing = packing.replace("namespace P3Preparation", "namespace P3BadPacking", 1)
    packing = packing.replace("P3Preparation.", "P3BadPacking.")
    (target / "P3BadPacking.lean").write_text(packing, encoding="utf-8")
    print("Generated digest-omission and wrong-direction-packing proof mutants")


if __name__ == "__main__":
    main()
