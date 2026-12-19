#!/usr/bin/env python3
"""Independent reference check for pinned NativeVm.Model.prepare and native_vm::prepare.

This is cross-language executable evidence, not a proof of Rust or machine correctness.
The intended program is generated independently of the observed prepared words.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys

MASK = (1 << 64) - 1
RC = (
    0x0000000000000001, 0x0000000000008082, 0x800000000000808A,
    0x8000000080008000, 0x000000000000808B, 0x0000000080000001,
    0x8000000080008081, 0x8000000000008009, 0x000000000000008A,
    0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
    0x000000008000808B, 0x800000000000008B, 0x8000000000008089,
    0x8000000000008003, 0x8000000000008002, 0x8000000000000080,
    0x000000000000800A, 0x800000008000000A, 0x8000000080008081,
    0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
)
RHO = (0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39,
       41, 45, 15, 21, 8, 18, 2, 61, 56, 14)


def rotate(x: int, n: int) -> int:
    return ((x << n) | (x >> (64 - n))) & MASK if n else x


def permutation(a: list[int]) -> None:
    for rc in RC:
        c = [a[x] ^ a[x+5] ^ a[x+10] ^ a[x+15] ^ a[x+20] for x in range(5)]
        d = [c[(x-1) % 5] ^ rotate(c[(x+1) % 5], 1) for x in range(5)]
        for i in range(25):
            a[i] ^= d[i % 5]
        b = [0] * 25
        for i in range(25):
            x, y = i % 5, i // 5
            b[y + 5*((2*x+3*y) % 5)] = rotate(a[i], RHO[i])
        for y in range(5):
            for x in range(5):
                a[5*y+x] = b[5*y+x] ^ ((~b[5*y+(x+1) % 5] & MASK) & b[5*y+(x+2) % 5])
        a[0] ^= rc


def keccak256(data: bytes) -> bytes:
    """Ethereum Keccak-256 (domain suffix 0x01), not NIST SHA3-256."""
    rate = 136
    buf = bytearray(data) + bytearray(b'\x01')
    buf.extend(b'\x00' * (-len(buf) % rate))
    buf[-1] |= 0x80
    a = [0] * 25
    for start in range(0, len(buf), rate):
        block = buf[start:start+rate]
        for i in range(rate // 8):
            a[i] ^= int.from_bytes(block[8*i:8*(i+1)], 'little')
        permutation(a)
    return b''.join(v.to_bytes(8, 'little') for v in a[:4])


def fixture(n: int, version: str) -> list[int]:
    assert n in (1, 2, 512, 1024) and version in ('A', 'B')
    result = [0] * (16 * n)
    for pc in range(n):
        result[3*n+pc] = 1  # Valid XOR opcode
        result[4*n+pc] = pc + 1
        result[5*n+pc] = 3*pc + 7
        result[6*n+pc] = 5*pc + 13
    if version == 'B':
        result[4*n] += 1
    return result


def reference(words: list[int]) -> list[int]:
    data = b'leanvm-v1' + b''.join(struct.pack('<Q', word) for word in words)
    result = list(struct.unpack('<4Q', keccak256(data))) + [len(words)]
    for start in range(0, len(words), 8192):
        members: dict[int, list[int]] = {}
        for pos, word in enumerate(words[start:start+8192]):
            if word:
                members.setdefault(word, []).append(pos)
        keys = sorted(members, key=lambda x: (len(members[x]), x))
        result.append(len(keys))
        for word in keys:
            positions = members[word]
            result.extend((word, len(positions)))
            for first in range(0, len(positions), 4):
                packed = sum(v << (16*i) for i, v in enumerate(positions[first:first+4]))
                result.append(packed)
    return result


def read_words(path: Path) -> list[int]:
    data = path.read_bytes()
    if len(data) % 8:
        raise ValueError(f'not a word array: {path}')
    return list(struct.unpack(f'<{len(data)//8}Q', data))


def first_difference(expected: list[int], actual: list[int]) -> dict | None:
    for i, (x, y) in enumerate(zip(expected, actual)):
        if x != y:
            return dict(index=i, expected=x, actual=y)
    if len(expected) != len(actual):
        return dict(index=min(len(expected), len(actual)),
                    expected_length=len(expected), actual_length=len(actual))
    return None


def audit(directory: Path, sizes: tuple[int, ...] = (1, 2, 512, 1024)) -> dict:
    entries = []
    for n in sizes:
        prepared = {}
        for v in ('A', 'B'):
            stem = f'{v}-n{n}'
            observed_raw = read_words(directory / f'{stem}.raw.u64')
            intended = fixture(n, v)
            assert observed_raw == intended, f'{stem}: program provenance mismatch'
            captured = read_words(directory / f'{stem}.prep.u64')
            expected = reference(intended)
            delta = first_difference(expected, captured)
            assert delta is None, f'{stem}: native/model mismatch {delta}'
            ctx = read_words(directory / f'{stem}.ctx.u64')
            assert len(ctx) == 10 and ctx[3] == len(captured)
            assert ctx[9] == 100196
            prepared[v] = captured
            entries.append(dict(case=stem, original_upstream_admission='passed-in-Rust',
                                source_model_equivalence='reference-checked',
                                raw_words=len(intended), prepared_words=len(captured),
                                prepared_sha256=hashlib.sha256(
                                    (directory / f'{stem}.prep.u64').read_bytes()).hexdigest()))
        a, b = prepared['A'], prepared['B']
        assert a != b and len(fixture(n, 'A')) == len(fixture(n, 'B'))
        tests = {
            'different-valid-guest': b,
            'iv-first-word': [a[0]^1, *a[1:]],
            'wrong-header-length': [*a[:4], a[4]+1, *a[5:]],
            'truncated-tail': a[:-1],
            'extra-word': [*a, 0],
            'wrong-block-count': [*a[:5], a[5]+1, *a[6:]],
        }
        for label, wrong in tests.items():
            assert first_difference(a, wrong) is not None, f'{n}: negative control {label}'
        entries.append(dict(case=f'negative-controls-n{n}', outcome='all-rejected',
                            cross_guest_first_mismatch=first_difference(a, b),
                            rejected=list(tests)))
    return dict(conclusion='Empirical native Rust/reference match; no Lean machine proof',
                cases=entries)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--fixtures', type=Path)
    parser.add_argument('--report', type=Path)
    parser.add_argument('--only-n', type=int, choices=(1, 2, 512, 1024))
    args = parser.parse_args()
    if sys.flags.optimize:
        raise RuntimeError('optimized Python would disable fail-closed assertions')
    assert keccak256(b'').hex() == 'c5d2460186f7233c927e7db2dcc703c0e500b653ca82273b7bfad8045d85a470'
    assert keccak256(b'abc').hex() == '4e03657aea45a94fc7d47ba826c8d667c0d1e6e33a64a036ec44f58fa12d6c45'
    print('PASS: independent Keccak-256 known-answer tests')
    if args.fixtures:
        result = audit(args.fixtures, (args.only_n,) if args.only_n is not None else (1, 2, 512, 1024))
        if args.report:
            args.report.parent.mkdir(parents=True, exist_ok=True)
            args.report.write_text(json.dumps(result, indent=2, sort_keys=True) + '\n')
        print(json.dumps(result, indent=2, sort_keys=True))


if __name__ == '__main__':
    try:
        main()
    except (AssertionError, OSError, ValueError) as error:
        print(f'FAIL: {error}', file=sys.stderr)
        sys.exit(1)
