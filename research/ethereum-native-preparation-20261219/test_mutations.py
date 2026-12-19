#!/usr/bin/env python3
"""Reject altered prepared buffers through the entire evidence checker.

This checks the test oracle's sensitivity, not a vulnerability or a machine proof.
"""
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile


def load(path: Path) -> list[int]:
    data = path.read_bytes()
    if len(data) % 8:
        raise ValueError(f'not a word array: {path}')
    return list(struct.unpack(f'<{len(data) // 8}Q', data))


def write(path: Path, data: list[int]) -> None:
    path.write_bytes(struct.pack(f'<{len(data)}Q', *data))


def shuffled_tie(words: list[int]) -> list[int]:
    count = words[5]
    groups = []
    pos = 6
    for _ in range(count):
        start = pos
        pos += 2 + (words[pos + 1] + 3) // 4
        groups.append(words[start:pos])
    for i in range(len(groups)-1):
        if groups[i][1] == groups[i+1][1] and groups[i] != groups[i+1]:
            groups[i], groups[i+1] = groups[i+1], groups[i]
            return words[:6] + [v for group in groups for v in group] + words[pos:]
    raise AssertionError('no equal-frequency pair to mutate')


def bad_padding(words: list[int]) -> list[int]:
    count = words[5]
    pos = 6
    result = words.copy()
    for _ in range(count):
        n = words[pos + 1]
        if n % 4:
            last = pos + 1 + (n + 3) // 4
            result[last] ^= 1 << (16 * (n % 4))
            return result
        pos += 2 + (n + 3) // 4
    raise AssertionError('no partially filled position word')


def cases(n: int, words: list[int], other: list[int]) -> list[tuple[str, list[int]]]:
    assert words != other
    controls = [
        ('different-valid-guest', other),
        ('iv-only', [words[0] ^ 1, *words[1:]]),
        ('header-length', [*words[:4], words[4] + 1, *words[5:]]),
        ('wrong-member-count', [*words[:5], words[5] + 1, *words[6:]]),
        ('truncate', words[:-1]),
        ('append', words + [0]),
    ]
    if n == 2:
        controls.extend([('noncanonical-tie', shuffled_tie(words)),
                         ('noncanonical-padding', bad_padding(words))])
    return controls


def main() -> None:
    if sys.flags.optimize:
        raise RuntimeError('optimized Python would disable assertions')
    if len(sys.argv) != 3:
        raise SystemExit('usage: test_mutations.py FIXTURES CHECKER')
    source, checker = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    count = 0
    for n in (1, 2, 512, 1024):
        a = load(source / f'A-n{n}.prep.u64')
        b = load(source / f'B-n{n}.prep.u64')
        for description, mutated in cases(n, a, b):
            with tempfile.TemporaryDirectory(prefix='p0-mutation-') as name:
                root = Path(name) / 'fixtures'
                shutil.copytree(source, root)
                write(root / f'A-n{n}.prep.u64', mutated)
                proc = subprocess.run(
                    [sys.executable, str(checker), '--fixtures', str(root), '--only-n', str(n)],
                    text=True, capture_output=True, timeout=90, check=False,
                )
                if proc.returncode == 0 or f'A-n{n}' not in proc.stderr:
                    raise AssertionError(
                        f'checker escaped {description} n={n}: '
                        f'exit={proc.returncode} stderr={proc.stderr[:300]}'
                    )
            count += 1
    # Loss of independently supplied program provenance must fail closed.
    with tempfile.TemporaryDirectory(prefix='p0-provenance-') as name:
        root = Path(name) / 'fixtures'
        shutil.copytree(source, root)
        (root / 'A-n2.raw.u64').unlink()
        proc = subprocess.run(
            [sys.executable, str(checker), '--fixtures', str(root), '--only-n', '2'],
            capture_output=True, text=True, timeout=90, check=False,
        )
        if proc.returncode == 0 or 'FAIL:' not in proc.stderr:
            raise AssertionError('missing program provenance was not rejected')
    print(f'PASS: {count} full-checker binary mutations rejected; missing provenance rejected')


if __name__ == '__main__':
    main()
