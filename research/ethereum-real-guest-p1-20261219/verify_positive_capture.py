#!/usr/bin/env python3
"""Independent fail-closed audit of actual accepting aggregate machine-entry snapshot."""

import argparse
import hashlib
import json
from pathlib import Path
import sys


def digest(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def validate(snapshot: dict, prepared: Path, binary: Path) -> None:
    assert snapshot["assembly_entry_reached"] is True
    assert snapshot["assembly_symbol"] == "__leanvm_proved_vm_verify"
    assert snapshot["status"] == "empirically_confirmed_under_one_linked_execution"
    assert snapshot["entry_program_sha256"] == digest(prepared)
    assert snapshot["expected_program_sha256"] == digest(prepared)
    assert snapshot["linked_library_sha256"] == digest(binary)
    assert snapshot["entry_program_bytes"] == prepared.stat().st_size
    ctx = snapshot["context_words"]
    assert isinstance(ctx, list) and len(ctx) == 10
    assert 0 < ctx[1] < (1 << 32), "a positive execution proof must have supported length"
    assert ctx[3] * 8 == prepared.stat().st_size
    assert ctx[9] == snapshot["work_words"] == 100196
    assert ctx[2] != 0 and ctx[2] % 8 == 0
    assert ctx[8] != 0 and ctx[8] % 8 == 0
    assert snapshot["entry_rsp"] % 16 == 8
    assert snapshot["context_address"] % 8 == 0
    assert snapshot["return_pc"] != 0
    assert snapshot["entry_pc"] != 0
    assert snapshot["verdict"] == 1
    assert snapshot["callee_saved_preserved"] is True
    assert snapshot["direction_flag_preserved"] is True
    assert snapshot["input_buffers_unchanged"] is True
    intervals = [(snapshot["context_address"], 80),
                 (ctx[2], ctx[3] * 8),
                 (ctx[8], ctx[9] * 8)]
    for a, length in intervals:
        assert a + length < 1 << 64
    intervals.sort()
    assert all(left + n <= right for (left, n), (right, _) in zip(intervals, intervals[1:]))


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--capture", type=Path, required=True)
    parser.add_argument("--prepared", type=Path, required=True)
    parser.add_argument("--binary", type=Path, required=True)
    args = parser.parse_args()
    if sys.flags.optimize:
        raise RuntimeError("Python -O disables fail-closed assertions")
    snapshot = json.loads(args.capture.read_text())
    validate(snapshot, args.prepared, args.binary)
    print("PASS: original linked assembly accepted genuine aggregate proof against exact canonical guest")
    # Negative controls ensure that substitution and a false verdict fail this audit.
    altered = dict(snapshot, entry_program_sha256="0" * 64)
    try:
        validate(altered, args.prepared, args.binary)
    except AssertionError:
        pass
    else:
        raise AssertionError("altered program digest escaped verification")
    altered = dict(snapshot, verdict=0)
    try:
        validate(altered, args.prepared, args.binary)
    except AssertionError:
        pass
    else:
        raise AssertionError("wrong machine verdict escaped verification")
    print("PASS: two record-tampering controls refused")


if __name__ == "__main__":
    try:
        main()
    except (AssertionError, KeyError, OSError, TypeError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
