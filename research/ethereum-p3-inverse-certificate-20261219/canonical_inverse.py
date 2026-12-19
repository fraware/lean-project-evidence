#!/usr/bin/env python3
"""Independent canonical inverse for the pinned leanVM native prepared-program format.

Evidence scope:
- The Rust preparer is NOT called here.
- Every sparse block is decoded and must reconstruct the supplied, independent raw
  bytecode verbatim.
- Every decoded block is re-encoded from the raw words; the result must match
  the original prepared bytes exactly, including order and zero padding.
- The IV is checked against an independently pinned verifier IV, whose
  cryptographic computation was checked separately by the original verifier.
- Exact file SHA-256 identities, lengths and protocol metadata are pinned.

This is an executable checker. It is not a Lean theorem proving universal Rust
preparation correctness or the behavior of physical machine memory.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import mmap
from pathlib import Path
import struct
import sys
from typing import BinaryIO

BLOCK = 8192
POSITIONS_PER_WORD = 4
MASK64 = (1 << 64) - 1
EXPECTED = {
    "raw_words": 8_388_608,
    "prepared_words": 1_021_460,
    "raw_sha256": "11b60dc963d683ceeb15a1182d2088aa1f446f3f9cd4919f3583da8e4938e796",
    "prepared_sha256": "d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203",
    "iv_hex": "80ac70ec3ba10d1e2d316ed259ab9ad4493fb94745826e9177b8c9764330f251",
}


class DecodeError(ValueError):
    """Malformed or noncanonical prepared-program image."""


def need(test: bool, reason: str) -> None:
    if not test:
        raise DecodeError(reason)


def checksum(path: Path) -> str:
    with path.open("rb") as handle:
        return hashlib.file_digest(handle, "sha256").hexdigest()


class Reader:
    """Bounded little-endian 64-bit word reader over read-only mapped bytes."""

    def __init__(self, data: mmap.mmap):
        need(len(data) % 8 == 0, "prepared image is not word-aligned")
        self.data = data
        self.cursor = 0
        self.count = len(data) // 8

    def next(self) -> int:
        if self.cursor >= self.count:
            raise DecodeError(f"truncated prepared image at word {self.cursor}")
        value = struct.unpack_from("<Q", self.data, 8 * self.cursor)[0]
        self.cursor += 1
        return value


def decode_block(reader: Reader, original: list[int], block_number: int) -> dict:
    """Decode and independently re-encode one canonical sparse block."""
    size = len(original)
    count = reader.next()
    need(count <= size, f"block {block_number}: impossible member count {count}")
    visited = bytearray(size)
    reconstructed = [0] * size
    previous_key: tuple[int, int] | None = None
    seen_values: set[int] = set()
    groups: list[tuple[int, list[int]]] = []
    first_word = reader.cursor - 1

    for group_index in range(count):
        value = reader.next()
        occurrences = reader.next()
        need(value != 0, f"block {block_number}: zero-valued member")
        need(value not in seen_values, f"block {block_number}: repeated member value {value}")
        seen_values.add(value)
        need(0 < occurrences <= size, f"block {block_number}: invalid occurrence count")
        key = (occurrences, value)
        need(previous_key is None or previous_key < key,
             f"block {block_number}: noncanonical member ordering at group {group_index}")
        previous_key = key

        positions: list[int] = []
        last_pos = -1
        remaining = occurrences
        while remaining:
            packed = reader.next()
            lanes = min(POSITIONS_PER_WORD, remaining)
            need((packed >> (16 * lanes)) == 0,
                 f"block {block_number}: nonzero unused position bits")
            for lane in range(lanes):
                pos = (packed >> (16 * lane)) & 0xFFFF
                need(pos < size, f"block {block_number}: out-of-range position {pos}")
                need(pos > last_pos, f"block {block_number}: positions not strictly increasing")
                need(visited[pos] == 0, f"block {block_number}: repeated occupied position {pos}")
                visited[pos] = 1
                reconstructed[pos] = value
                positions.append(pos)
                last_pos = pos
            remaining -= lanes
        groups.append((value, positions))

    need(reconstructed == original,
         f"block {block_number}: decoded program differs from intended raw program")

    # Completely independent reconstruction of serialization from the source
    # raw words (not the groups just decoded), including stable tie ordering.
    members: dict[int, list[int]] = {}
    for position, word in enumerate(original):
        if word:
            members.setdefault(word, []).append(position)
    canonical = [len(members)]
    for value in sorted(members, key=lambda x: (len(members[x]), x)):
        positions = members[value]
        canonical.extend((value, len(positions)))
        for start in range(0, len(positions), POSITIONS_PER_WORD):
            packed = 0
            for lane, position in enumerate(positions[start:start + POSITIONS_PER_WORD]):
                packed |= position << (16 * lane)
            canonical.append(packed)
    actual = [struct.unpack_from("<Q", reader.data, 8 * i)[0]
              for i in range(first_word, reader.cursor)]
    need(actual == canonical,
         f"block {block_number}: prepared serialization differs from canonical encoding")
    return {"members": count, "nonzero_positions": sum(visited),
            "prepared_words": reader.cursor - first_word}


def _parse_metadata(path: Path) -> dict[str, str]:
    result: dict[str, str] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        need(line.count("=") == 1, "invalid metadata line")
        key, value = line.split("=", 1)
        need(bool(key) and key not in result, "duplicate/empty metadata field")
        result[key] = value
    return result


def audit(raw_path: Path, prep_path: Path, meta_path: Path,
          *, pin: bool = True) -> dict:
    raw_hash = checksum(raw_path)
    prepared_hash = checksum(prep_path)
    with raw_path.open("rb") as raw_file, prep_path.open("rb") as prepared_file:
        need(raw_path.stat().st_size % 8 == 0, "raw file is not word-aligned")
        need(prep_path.stat().st_size % 8 == 0, "prepared file is not word-aligned")
        need(raw_path.stat().st_size > 0, "empty intended guest")
        raw_map = mmap.mmap(raw_file.fileno(), 0, access=mmap.ACCESS_READ)
        prep_map = mmap.mmap(prepared_file.fileno(), 0, access=mmap.ACCESS_READ)
        try:
            reader = Reader(prep_map)
            iv = bytes(prep_map[:32])
            declared_n = struct.unpack_from("<Q", prep_map, 32)[0]
            raw_n = len(raw_map) // 8
            need(reader.count >= 5, "prepared image has no complete header")
            need(declared_n == raw_n, "declared bytecode length differs from raw")
            metadata = _parse_metadata(meta_path)
            need(metadata.get("raw_words") == str(raw_n),
                 "guest metadata does not match the program")
            need(metadata.get("verifier_iv") == iv.hex(),
                 "preparer's IV differs from upstream verifier IV")
            need(metadata.get("callback_count") == "1"
                 and metadata.get("callback_rejected") == "true",
                 "callback identity provenance not established")
            if pin:
                need(raw_n == EXPECTED["raw_words"], "pinned raw word count changed")
                need(reader.count == EXPECTED["prepared_words"],
                     "pinned prepared word count changed")
                need(raw_hash == EXPECTED["raw_sha256"],
                     "pinned actual guest SHA-256 mismatch")
                need(prepared_hash == EXPECTED["prepared_sha256"],
                     "pinned prepared SHA-256 mismatch")
                need(iv.hex() == EXPECTED["iv_hex"], "pinned verifier IV mismatch")

            reader.cursor = 5
            total_members = 0
            total_nonzero = 0
            block_count = 0
            for start in range(0, raw_n, BLOCK):
                size = min(BLOCK, raw_n - start)
                raw_words = [word[0] for word in
                             struct.iter_unpack("<Q", raw_map[8 * start:8 * (start + size)])]
                result = decode_block(reader, raw_words, block_count)
                block_count += 1
                total_members += result["members"]
                total_nonzero += result["nonzero_positions"]
            need(reader.cursor == reader.count, "trailing prepared words after final block")
            return {
                "schema": "lean-ethereum/p3-inverse-certificate/v1",
                "verdict": "PASS",
                "evidence_class": "independent_executable_canonical_inverse",
                "proof_status": "not_a_Lean_kernel_proof",
                "source_raw_sha256": raw_hash,
                "source_prepared_sha256": prepared_hash,
                "source_raw_words": raw_n,
                "source_prepared_words": reader.count,
                "pinned_canonical_guest": pin,
                "verifier_iv": iv.hex(),
                "blocks": block_count,
                "distinct_block_members_total": total_members,
                "nonzero_raw_positions_total": total_nonzero,
                "checked_conditions": [
                    "every block reconstructed original guest words",
                    "every original block independently re-encodes to its exact prepared bytes",
                    "all values nonzero and distinct within each block",
                    "stable canonical ordering by (frequency, value)",
                    "all positions in-range, strictly increasing and disjoint",
                    "all unused packed position bits zero",
                    "exact lengths, no trailing words, IV matches original verifier",
                    "full independently pinned SHA-256 byte identities",
                ],
            }
        finally:
            raw_map.close()
            prep_map.close()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--raw", type=Path, required=True)
    parser.add_argument("--prepared", type=Path, required=True)
    parser.add_argument("--metadata", type=Path, required=True)
    parser.add_argument("--report", type=Path, required=True)
    parser.add_argument("--unpin", action="store_true",
                        help="only for synthetic negative-control fixtures")
    args = parser.parse_args()
    if sys.flags.optimize:
        raise RuntimeError("Python -O disables fail-closed assertions")
    try:
        result = audit(args.raw, args.prepared, args.metadata, pin=not args.unpin)
    except (DecodeError, OSError, ValueError, struct.error) as error:
        print(f"FAIL canonical inverse: {error}", file=sys.stderr)
        raise SystemExit(1) from error
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print("PASS canonical inverse:", json.dumps({
        key: result[key] for key in ("blocks", "distinct_block_members_total",
                                    "nonzero_raw_positions_total",
                                    "source_raw_sha256", "source_prepared_sha256")
    }, sort_keys=True))


if __name__ == "__main__":
    main()
