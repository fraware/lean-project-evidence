#!/usr/bin/env python3
"""Mutation and round-trip tests for the standalone prepared-program inverse.

Mutation controls are evaluated on small generated data so the exact full-size
guest need only be decoded once in CI. Every case traverses the same audit().
"""
from __future__ import annotations

import hashlib
from pathlib import Path
import struct
import tempfile

import canonical_inverse as inverse

REJECTION_COUNT = 0


def words_to_bytes(words: list[int]) -> bytes:
    return struct.pack(f"<{len(words)}Q", *words)


def sample_raw(n: int) -> list[int]:
    result = [0] * n
    for pos in range(n):
        if pos % 19 == 3:
            result[pos] = 17
        elif pos % 17 == 2:
            result[pos] = 9
        elif pos % 31 == 4:
            result[pos] = 31
    if n >= 16:
        result[5], result[7] = 71, 72
    return result


def encode(raw: list[int], iv: bytes) -> list[int]:
    assert len(iv) == 32
    result = [*struct.unpack("<4Q", iv), len(raw)]
    for start in range(0, len(raw), inverse.BLOCK):
        block = raw[start:start + inverse.BLOCK]
        members: dict[int, list[int]] = {}
        for pos, word in enumerate(block):
            if word:
                members.setdefault(word, []).append(pos)
        result.append(len(members))
        for value in sorted(members, key=lambda x: (len(members[x]), x)):
            positions = members[value]
            result.extend((value, len(positions)))
            for first in range(0, len(positions), 4):
                result.append(sum(p << (16 * i)
                                  for i, p in enumerate(positions[first:first + 4])))
    return result


def write_case(folder: Path, raw: list[int], prepared: list[int],
               iv: bytes) -> tuple[Path, Path, Path]:
    folder.mkdir(parents=True, exist_ok=True)
    raw_path, prep_path, meta_path = (
        folder / "raw.u64le", folder / "prepared.u64le", folder / "metadata.txt")
    raw_path.write_bytes(words_to_bytes(raw))
    prep_path.write_bytes(words_to_bytes(prepared))
    meta_path.write_text(
        f"raw_words={len(raw)}\nverifier_iv={iv.hex()}\n"
        "callback_count=1\ncallback_rejected=true\n", encoding="utf-8")
    return raw_path, prep_path, meta_path


def expect_rejection(root: Path, raw: list[int], prepared: list[int],
                     iv: bytes, reason: str) -> None:
    global REJECTION_COUNT
    raw_path, prep_path, meta_path = write_case(root, raw, prepared, iv)
    try:
        inverse.audit(raw_path, prep_path, meta_path, pin=False)
    except (inverse.DecodeError, struct.error, ValueError):
        REJECTION_COUNT += 1
        print(f"PASS reject: {reason}")
        return
    raise AssertionError(f"CHECKER FALSE APPROVAL: {reason}")


def main() -> None:
    if __import__("sys").flags.optimize:
        raise RuntimeError("Python -O disables assertions")
    iv = bytes(range(32))
    with tempfile.TemporaryDirectory(prefix="leanethereum-p3-") as name:
        base = Path(name)
        for size in (1, 16, 8192, 8193, 16384, 16400):
            raw = sample_raw(size)
            prepared = encode(raw, iv)
            paths = write_case(base / f"valid-{size}", raw, prepared, iv)
            result = inverse.audit(*paths, pin=False)
            assert result["verdict"] == "PASS"
            assert result["blocks"] == (size + inverse.BLOCK - 1) // inverse.BLOCK
            print(f"PASS canonical roundtrip: {size} words")

        raw = sample_raw(16)
        prep = encode(raw, iv)
        expect_rejection(base/"iv", raw, [prep[0] ^ 1, *prep[1:]], iv, "wrong IV")
        expect_rejection(base/"count", raw, [*prep[:4], len(raw)+1, *prep[5:]],
                         iv, "wrong declared raw length")
        expect_rejection(base/"zero-member", raw, [*prep[:6], 0, *prep[7:]],
                         iv, "zero-valued member")
        expect_rejection(base/"zero-occurrences", raw, [*prep[:7], 0, *prep[8:]],
                         iv, "zero occurrences")
        expect_rejection(base/"too-many-members", raw, [*prep[:5], 17, *prep[6:]],
                         iv, "impossible members")
        expect_rejection(base/"trailing", raw, [*prep, 0], iv,
                         "trailing prepared word")
        expect_rejection(base/"truncated", raw, prep[:-1], iv,
                         "truncated prepared word")
        wrong_raw = raw.copy()
        wrong_raw[3] = 123456
        expect_rejection(base/"different-program", wrong_raw, prep, iv,
                         "same-sized different intended raw program")
        # No canonical serializer emits a high nonzero position-padding lane
        # on any singleton member.
        groups = {}
        for pos, value in enumerate(raw):
            if value:
                groups.setdefault(value, []).append(pos)
        ordered = sorted(groups, key=lambda v: (len(groups[v]), v))
        singleton = next(v for v in ordered if len(groups[v]) == 1)
        at = 6
        for value in ordered:
            positions = groups[value]
            if value == singleton:
                packed_index = at + 2
                mutated = prep.copy()
                mutated[packed_index] |= 1 << 16
                expect_rejection(base/"padding", raw, mutated, iv,
                                 "nonzero unused packed position bits")
                mutated = prep.copy()
                mutated[packed_index] = len(raw)
                expect_rejection(base/"out-of-range", raw, mutated, iv,
                                 "position outside source block")
                break
            at += 2 + (len(positions)+3)//4
        # Swapping distinct equal-frequency groups must be refused.
        singles = [v for v in ordered if len(groups[v]) == 1]
        assert len(singles) >= 2
        value_idx = []
        at = 6
        for value in ordered:
            if value in singles:
                value_idx.append(at)
            at += 2 + (len(groups[value])+3)//4
        mutated = prep.copy()
        mutated[value_idx[0]], mutated[value_idx[1]] = (
            mutated[value_idx[1]], mutated[value_idx[0]])
        expect_rejection(base/"tie-order", raw, mutated, iv,
                         "noncanonical stable tie ordering")
        # A duplicate key or duplicated packed position corrupts canonicality.
        mutated = prep.copy()
        mutated[value_idx[1]] = mutated[value_idx[0]]
        expect_rejection(base/"duplicate-key", raw, mutated, iv,
                         "duplicate nonzero member value")
        mutated = prep.copy()
        mutated[value_idx[0]+2] = mutated[value_idx[1]+2]
        expect_rejection(base/"duplicate-position", raw, mutated, iv,
                         "duplicate positions across members")
        assert REJECTION_COUNT == 13, f"missing adversarial controls: {REJECTION_COUNT}"
        print(f"PASS: 6 positive sizes and {REJECTION_COUNT} adversarial mutations")


if __name__ == "__main__":
    main()
