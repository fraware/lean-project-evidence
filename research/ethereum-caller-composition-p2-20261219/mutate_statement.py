#!/usr/bin/env python3
"""Generate a negative Lean mutant omitting the caller's prepared-word binding.

The theorem should not elaborate. With no identity premise, the caller's entry
memory contains arbitrary words, while the upstream machine theorem expects
NativeVm.Model.prepare of the particular intended program.
"""

from argparse import ArgumentParser
from pathlib import Path


def main() -> None:
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()

    original = args.source.read_text(encoding="utf-8")
    deletions = (
        "    (hIdentity : observedWords = NativeVm.Model.prepare intendedBytecode)\n",
        "  subst observedWords\n",
    )
    for statement in deletions:
        if original.count(statement) != 1:
            raise ValueError(f"expected exactly one occurrence of: {statement.strip()}")
    mutated = original
    for statement in deletions:
        mutated = mutated.replace(statement, "")
    expected_name = "transports_verifier_correctness"
    if mutated.count(expected_name) != 2:
        raise ValueError("unexpected theorem source structure")
    mutated = mutated.replace(expected_name, "unbound_transport_mutant")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(mutated, encoding="utf-8")
    print("Generated candidate with identity premise and substitution removed")


if __name__ == "__main__":
    main()
