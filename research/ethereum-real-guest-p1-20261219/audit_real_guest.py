#!/usr/bin/env python3
"""Fail-closed, independent audit of the actual native-guest preparation evidence.

The producer runs the original Rust aggregation and native preparation code.
This checker validates artifact structure and binding identities, not a universal
Rust/Lean refinement theorem or the invocation of the pinned linked ELF.
"""

import argparse
import hashlib
import json
from pathlib import Path
import struct
import sys


def load_fields(path: Path) -> dict[str, str]:
    items = {}
    for line in path.read_text().splitlines():
        if line.count("=") != 1:
            raise ValueError(f"{path.name}: malformed field")
        k, v = line.split("=", 1)
        if not k or k in items:
            raise ValueError(f"{path.name}: duplicate/empty field {k!r}")
        items[k] = v
    return items


def sha(path: Path) -> str:
    with path.open("rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def word(path: Path, index: int) -> int:
    with path.open("rb") as f:
        f.seek(index * 8)
        b = f.read(8)
    if len(b) != 8:
        raise ValueError(f"{path}: missing word index {index}")
    return int.from_bytes(b, "little")


def check(directory: Path) -> dict:
    guest = load_fields(directory / "actual-guest.txt")
    mutation = load_fields(directory / "mutation.txt")
    assert set(guest) == {
        "protocol_version", "instructions", "raw_words",
        "bytecode_variables", "verifier_iv", "callback_count", "callback_rejected",
    }, f"unrecognized guest metadata: {sorted(guest)}"
    assert set(mutation) == {
        "pc", "operand_slot", "raw_word_index", "original", "mutated",
    }
    instructions = int(guest["instructions"])
    count = int(guest["raw_words"])
    assert instructions > 0 and instructions & (instructions - 1) == 0
    assert count == instructions * 16
    assert count.bit_length() - 1 == int(guest["bytecode_variables"])
    assert guest["protocol_version"] == "13", "protocol version changed"
    assert guest["callback_count"] == "1"
    assert guest["callback_rejected"] == "true"

    raw = directory / "actual-guest.raw.u64le"
    prepared = directory / "actual-guest.prepared.u64le"
    other = directory / "altered-valid-shape.prepared.u64le"
    assert raw.stat().st_size == count * 8, "wrong or truncated real program"
    assert prepared.stat().st_size % 8 == 0 and prepared.stat().st_size >= 5 * 8
    assert other.stat().st_size % 8 == 0 and other.stat().st_size >= 5 * 8
    assert word(prepared, 4) == count and word(other, 4) == count
    iv = bytes.fromhex(guest["verifier_iv"])
    assert len(iv) == 32
    assert prepared.open("rb").read(32) == iv, "prepared IV differs from guest's verifier IV"
    assert other.open("rb").read(32) != iv, "altered program has identical IV"
    assert sha(prepared) != sha(other), "altered preparation identical"

    index = int(mutation["raw_word_index"])
    pc = int(mutation["pc"])
    assert 0 <= pc < instructions and int(mutation["operand_slot"]) == 4
    assert index == 4 * instructions + pc
    assert word(raw, 3 * instructions + pc) == 1, "mutation not an XOR operand"
    original, mutated = int(mutation["original"]), int(mutation["mutated"])
    assert word(raw, index) == original
    assert mutated == original ^ 1, "unexpected mutation semantics"

    return {
        "statement": "Actual aggregation guest to hosted native-preparation identity",
        "status": "empirically_supported_not_formally_proved",
        "guest_protocol_version": int(guest["protocol_version"]),
        "guest_instructions": instructions,
        "guest_raw_words": count,
        "bytecode_variables": int(guest["bytecode_variables"]),
        "verifier_keccak_iv": iv.hex(),
        "raw_sha256": sha(raw),
        "native_prepared_sha256": sha(prepared),
        "native_prepared_words": prepared.stat().st_size // 8,
        "altered_prepared_sha256": sha(other),
        "altered_prepared_words": other.stat().st_size // 8,
        "mutation": {k: int(v) for k, v in mutation.items()},
        "assertions": [
            "real unified_guest was compiled by upstream Rust and passed its Bytecode::new shape check",
            "the execution callback was invoked once with that exact Program object",
            "native_vm::prepare's IV agrees with verifier::Bytecode::fiat_shamir_iv",
            "original and altered admitted raw programs have the same size",
            "the prepared buffer for the altered program is different",
            "actual hosted leanvm_verify rejected deliberately empty proof",
        ],
        "not_proved": [
            "the prepared OnceLock used inside the production bindings holds these exact words",
            "an actual pinned linked-assembly entry ran with these bytes",
            "any live MachineData satisfies every EntryPre, GOT, table, stack and placement premise",
            "universal Rust-to-Lean preparation refinement",
            "the x86 source-admission guard implements the Lean source model in machine semantics",
        ],
    }


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--directory", type=Path, required=True)
    p.add_argument("--report", type=Path, required=True)
    args = p.parse_args()
    if sys.flags.optimize:
        raise RuntimeError("Python -O disables critical fail-closed assertions")
    result = check(args.directory)
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
    print("PASS: actual guest callback identity, IV, raw/prepared lengths, SHA256 and cross-guest mutation")
    print(json.dumps({k: result[k] for k in ("guest_instructions", "guest_raw_words",
                     "native_prepared_words", "raw_sha256", "native_prepared_sha256")},
                     sort_keys=True))


if __name__ == "__main__":
    try:
        main()
    except (AssertionError, KeyError, OSError, UnicodeError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
