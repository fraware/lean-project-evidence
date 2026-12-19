#!/usr/bin/env python3
"""Symbolic size audit of the pinned leanVM native_vm::prepare serialization.

This is deterministic arithmetic/source analysis, NOT a Rust-to-Lean or
machine-execution proof. All enormous bytecodes are represented symbolically.
Pinned leanEthereum/leanVM: 398ed7f6921d3a17551df57e1c3ac2c22eee2903.
"""

from __future__ import annotations

from collections import Counter
from itertools import product
import json
import sys
from typing import Sequence
import unittest

BLOCK_WORDS = 1 << 13
PACKED_POSITIONS = 4
HEADER_WORDS = 5
BUS_BITS = 4
MAX_LOG_BYTECODE = 30
MACHINE_PREPARED_LIMIT = 1 << 32


def number_of_blocks(n: int) -> int:
    """Return the number of nonempty blocks for a nonnegative input length."""
    if n < 0:
        raise ValueError("input length must be nonnegative")
    return (n + BLOCK_WORDS - 1) // BLOCK_WORDS


def prepared_length_upper_bound(n: int) -> int:
    """Count the five-word header plus at most 1 + 3*block_len per block."""
    if n < 0:
        raise ValueError("input length must be nonnegative")
    return HEADER_WORDS + number_of_blocks(n) + 3 * n


def prepared_length_from_counts(bytecode: Sequence[int]) -> int:
    """Compute exact serialization length using independent frequency counts.

    This checks counts only, not the IV, data word order, or Rust execution.
    """
    total = HEADER_WORDS
    for start in range(0, len(bytecode), BLOCK_WORDS):
        block = bytecode[start : start + BLOCK_WORDS]
        frequencies = Counter(word for word in block if word != 0)
        total += 1 + 2 * len(frequencies)
        total += sum((count + PACKED_POSITIONS - 1) // PACKED_POSITIONS
                     for count in frequencies.values())
    return total


def symbolic_xor_instruction(slot: int, pc: int, instructions: int) -> int:
    """One word of the structurally admissible synthetic XOR instruction set."""
    if not (0 <= slot < 1 << BUS_BITS and 0 <= pc < instructions):
        raise ValueError("slot or program counter out of range")
    if slot == 3:
        return 1
    if slot in (4, 5, 6):
        return pc + 1
    return 0


def maximum_admitted_xor_operand_lower_bound() -> int:
    """Count only the three independent, distinct-operand regions."""
    instructions = 1 << MAX_LOG_BYTECODE
    if instructions % BLOCK_WORDS:
        raise AssertionError("symbolic decomposition expects full blocks")
    return 3 * (instructions // BLOCK_WORDS) * (1 + 3 * BLOCK_WORDS)


def audit() -> dict[str, int | bool]:
    """Produce checked exact integer comparisons for formal proof planning."""
    safe_n = 1 << 30
    admitted_n = (1 << BUS_BITS) * (1 << MAX_LOG_BYTECODE)
    safe_size_upper_bound = prepared_length_upper_bound(safe_n)
    operand_lower_bound = maximum_admitted_xor_operand_lower_bound()
    assert admitted_n == 1 << 34
    assert safe_size_upper_bound < MACHINE_PREPARED_LIMIT
    assert operand_lower_bound >= MACHINE_PREPARED_LIMIT
    assert admitted_n + 2 < 1 << 64
    assert 9 + 8 * admitted_n < 1 << 63
    return {
        "input_length_sufficient_for_machine_size": safe_n,
        "prepared_length_upper_bound_at_sufficient_input": safe_size_upper_bound,
        "max_structurally_admitted_input_words": admitted_n,
        "max_xor_family_three_operand_regions_prepared_words_lower_bound": operand_lower_bound,
        "machine_prepared_length_limit_exclusive": MACHINE_PREPARED_LIMIT,
        "universal_machine_size_claim_over_max_admitted_length_is_false": True,
    }


class PreparationBoundsTests(unittest.TestCase):
    """Check independent small inputs and arithmetic/large-block boundaries."""

    def test_exhaustive_small_alphabet(self) -> None:
        for n in range(9):
            for words in product((0, 1, 2), repeat=n):
                observed = prepared_length_from_counts(words)
                self.assertLessEqual(observed, prepared_length_upper_bound(n), words)

    def test_chunk_boundaries(self) -> None:
        for n in (8191, 8192, 8193, 16383, 16384, 16385):
            for words in (
                [0] * n,
                [7] * n,
                list(range(1, n + 1)),
                [i % 5 for i in range(n)],
            ):
                observed = prepared_length_from_counts(words)
                self.assertLessEqual(observed, prepared_length_upper_bound(n))
                self.assertGreaterEqual(
                    observed, HEADER_WORDS + number_of_blocks(n)
                )

    def test_full_distinct_blocks_saturate_bound(self) -> None:
        for n in (8192, 16384):
            words = list(range(1, n + 1))
            self.assertEqual(
                prepared_length_from_counts(words), prepared_length_upper_bound(n)
            )

    def test_symbolic_program_qualifies_for_validator_shape(self) -> None:
        instructions = 1 << MAX_LOG_BYTECODE
        self.assertEqual((instructions << BUS_BITS).bit_length(), 35)
        for pc in (0, 1, 8191, 8192, instructions - 1):
            self.assertEqual(
                [symbolic_xor_instruction(s, pc, instructions)
                 for s in range(3)], [0, 0, 0]
            )
            self.assertEqual(symbolic_xor_instruction(3, pc, instructions), 1)
            self.assertTrue(all(
                symbolic_xor_instruction(s, pc, instructions) == 0
                for s in range(7, 16)
            ))
            self.assertTrue(all(
                symbolic_xor_instruction(s, pc, instructions) > 0
                for s in (4, 5, 6)
            ))
        self.assertGreater(
            maximum_admitted_xor_operand_lower_bound(),
            MACHINE_PREPARED_LIMIT,
        )

    def test_exact_numeric_envelope(self) -> None:
        report = audit()
        self.assertEqual(
            report["prepared_length_upper_bound_at_sufficient_input"], 3221356549
        )
        self.assertEqual(
            report["max_xor_family_three_operand_regions_prepared_words_lower_bound"],
            9664069632,
        )
        self.assertEqual(prepared_length_from_counts([]), HEADER_WORDS)
        with self.assertRaises(ValueError):
            number_of_blocks(-1)


if __name__ == "__main__":
    if sys.flags.optimize:
        raise RuntimeError("optimized Python would disable fail-closed assertions")
    print(json.dumps(audit(), sort_keys=True, indent=2))
    unittest.main(argv=[__file__], verbosity=2)
