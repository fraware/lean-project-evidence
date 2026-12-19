#!/usr/bin/env python3
"""Generate kernel-checked numeric EntryPre obligations for a real ACCEPTING VM call.

The linked-entry snapshot is from the unmodified upstream C ABI, and is
independently tied to the canonical real guest via a complete byte comparison.
This checker proves arithmetic facts about the captured pointers and lengths.

It does not prove that the physical memory contains the recorded bytes, that
Rust OnceLock refines an abstract cache, or that GDB is a trusted kernel input.
"""

import argparse
import hashlib
import json
from pathlib import Path
import sys

EXPECTED_PREPARED_SHA = "d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203"
EXPECTED_ELF_SHA = "55c1a62755b2a82fd20ec1a6fd3c1e5ecbfcc217d7ece1a344b7447cf6cecb8e"
STACK_BYTES = 18768
WORK_WORDS = 100196
RAW_WORDS = 8388608


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--capture", type=Path, required=True)
    p.add_argument("--prepared", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--mutate-overlap", action="store_true")
    args = p.parse_args()
    if sys.flags.optimize:
        raise RuntimeError("Python -O disables assertions")

    capture = json.loads(args.capture.read_text(encoding="utf-8"))
    ctx = capture["context_words"]
    assert isinstance(ctx, list) and len(ctx) == 10
    assert capture["verdict"] == 1
    assert capture["linked_library_sha256"] == EXPECTED_ELF_SHA
    assert capture["entry_program_sha256"] == EXPECTED_PREPARED_SHA
    assert capture["entry_program_bytes"] == args.prepared.stat().st_size
    with args.prepared.open("rb") as f:
        assert hashlib.file_digest(f, "sha256").hexdigest() == EXPECTED_PREPARED_SHA
    assert ctx[3] * 8 == capture["entry_program_bytes"]
    assert ctx[9] == capture["work_words"] == WORK_WORDS
    assert 0 < ctx[1] < (1 << 32)
    assert capture["entry_rsp"] % 16 == 8

    # Synthetic mutant overlaps the context deliberately; Lean must reject it.
    program_addr = capture["context_address"] + 8 if args.mutate_overlap else ctx[2]
    script = f'''import Bridge.NativeVm.Entry
import Bridge.VmAsm.Statement.Sizes

namespace P3PositiveEntry

private def ctx : UInt64 := {capture["context_address"]}
private def proofPtr : UInt64 := {ctx[0]}
private def proofLen : Nat := {ctx[1]}
private def progLen : Nat := {ctx[3]}
private def expectedRawLen : Nat := {RAW_WORDS}
private def rsp : UInt64 := {capture["entry_rsp"]}
private def stackStart : UInt64 := {capture["entry_rsp"] - STACK_BYTES}
private def areas : NativeVm.Entry.Areas := {{
  proof := proofPtr
  program := {program_addr}
  work := {ctx[8]}
  workCount := {ctx[9]}
}}

/--
All numerical count, address, alignment, separation and ABI-stack-geometry
premises for this one genuine accepting execution at the original linked entry.

This is NOT the full EntryPre: contents, readability, GOT/rodata placement,
actual Rust semantics, and executable-to-Kraken simulation are separate.
-/
theorem numeric_entry_obligations :
    NativeVm.Entry.CountsOk areas proofLen progLen ∧
    NativeVm.Entry.AreasOk areas proofLen ∧
    NativeVm.Transcript.Fits ctx NativeVm.Entry.ctxWords ∧
    NativeVm.Transcript.Fits areas.program progLen ∧
    NativeVm.Transcript.Fits areas.work areas.workCount.toNat ∧
    NativeRustcVm.Apart ctx.toBitVec (8 * NativeVm.Entry.ctxWords)
      areas.proof.toBitVec proofLen ∧
    NativeVm.Transcript.Disj ctx NativeVm.Entry.ctxWords areas.program progLen ∧
    NativeVm.Transcript.Disj ctx NativeVm.Entry.ctxWords areas.work areas.workCount.toNat ∧
    NativeRustcVm.Apart areas.proof.toBitVec proofLen
      areas.work.toBitVec (8 * areas.workCount.toNat) ∧
    NativeVm.Transcript.Disj areas.program progLen areas.work areas.workCount.toNat ∧
    NativeRustcVm.Apart areas.proof.toBitVec proofLen
      areas.program.toBitVec (8 * progLen) ∧
    NativeRustcVm.Apart ctx.toBitVec (8 * NativeVm.Entry.ctxWords)
      stackStart.toBitVec (VmAsm.Statement.leanvmStackSizeX64 + 8) ∧
    NativeRustcVm.Apart areas.proof.toBitVec proofLen
      stackStart.toBitVec (VmAsm.Statement.leanvmStackSizeX64 + 8) ∧
    NativeRustcVm.Apart areas.program.toBitVec (8 * progLen)
      stackStart.toBitVec (VmAsm.Statement.leanvmStackSizeX64 + 8) ∧
    NativeRustcVm.Apart areas.work.toBitVec (8 * areas.workCount.toNat)
      stackStart.toBitVec (VmAsm.Statement.leanvmStackSizeX64 + 8) ∧
    areas.proof.toNat + proofLen < 2 ^ 64 ∧
    rsp.toNat % 16 = 8 ∧
    rsp.toNat + 8 ≤ 2 ^ 64 ∧
    VmAsm.Statement.leanvmStackSizeX64 ≤ rsp.toNat ∧
    stackStart = rsp - VmAsm.Statement.leanvmStackSizeX64.toUInt64 ∧
    expectedRawLen < 2 ^ 64 := by
  dsimp [NativeVm.Entry.CountsOk, NativeVm.Entry.AreasOk,
    NativeVm.Transcript.Fits, NativeVm.Transcript.Disj,
    NativeRustcVm.Apart, NativeVm.Entry.ctxWords,
    VmAsm.Statement.leanvmStackSizeX64,
    ctx, proofPtr, proofLen, progLen, rsp, stackStart, areas, expectedRawLen]
  decide +kernel

#print axioms P3PositiveEntry.numeric_entry_obligations

end P3PositiveEntry
'''
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(script, encoding="utf-8")
    print("GENERATED:", "OVERLAPPING negative control" if args.mutate_overlap
          else "true positive entry", "proofBytes=", ctx[1],
          "preparedWords=", ctx[3], "stackBytes=", STACK_BYTES)


if __name__ == "__main__":
    try:
        main()
    except (AssertionError, KeyError, OSError, TypeError, ValueError) as err:
        print(f"FAIL: {err}", file=sys.stderr)
        sys.exit(1)
