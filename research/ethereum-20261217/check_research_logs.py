#!/usr/bin/env python3
"""Check exact diagnostic outputs and the new declarations' axiom footprints."""
import argparse
import re
from pathlib import Path

THEOREMS = (
    "entryOfSlots_instructionSlots", "decodeSlots_eq_some_iff",
    "decodeSlots_eq_none_iff", "stackRows_of_decodable",
    "canonical_flag_lt", "flag_decoder_rejects_high_bits",
    "flagModel_eq_decoder", "derefGuard_eq_decoder", "entryGuard_eq_decode",
    "rowGuard_eq_decode", "rowGuard_eq_true_iff", "opcode_word_codes",
    "shapeModel_iff", "stackRows_eq_ofFn", "stackRows_length",
    "stackRows_rawRows", "rawRows_stackRows", "rawProgramGuard_iff",
    "flagImage_eq_decoder",
)
ALLOWED = {"propext", "Classical.choice", "Quot.sound"}


def check_flags(log: str) -> None:
    expected = sorted({
        (1 << bit) | inp | out
        for bit in range(3, 13)
        for inp in (0, 1, 4)
        for out in ((0, 2) if bit == 3 else (0,))
    })
    found = re.findall(r"^RESEARCH_FLAGS=([0-9,]+)\s*$", log, re.M)
    high = re.findall(r"^RESEARCH_HIGH_REJECTED=(\d+)\s*$", log, re.M)
    if found != [",".join(map(str, expected))] or high != [str(len(expected) * 51)]:
        raise SystemExit("missing, duplicate, or inconsistent flag results")
    print(f"PASS: exact {len(expected)}-word flag image and {len(expected)*51} high-bit rejections")


def check_axioms(log: str) -> None:
    for short in THEOREMS:
        name = "LeanVM.Arithmetization.Research." + short
        prefix = re.escape("'" + name + "'")
        matches = list(re.finditer(
            prefix + r"\s+(?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)",
            log,
        ))
        if len(matches) != 1:
            raise SystemExit(f"missing or duplicate axiom footprint: {name}")
        axioms = {x.strip() for x in (matches[0].group(1) or "").split(",") if x.strip()}
        if not axioms <= ALLOWED:
            raise SystemExit(f"unexpected axioms in {name}: {sorted(axioms - ALLOWED)}")
        print(f"PASS: {name}: {sorted(axioms)}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=("flags", "axioms"))
    parser.add_argument("log", type=Path)
    args = parser.parse_args()
    log = args.log.read_text(encoding="utf-8")
    (check_flags if args.mode == "flags" else check_axioms)(log)


if __name__ == "__main__":
    main()
