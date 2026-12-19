#!/usr/bin/env python3
"""Generate a Lean 4 witness for numeric EntryPre premises from the real VM entry.

Only captured address arithmetic is proved. Memory mapping and contents,
Rust preparation correctness and the full NativeVm.Entry.EntryPre are
independent, still-open proof obligations.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--capture", required=True, type=Path)
    p.add_argument("--prepared", required=True, type=Path)
    p.add_argument("--metadata", required=True, type=Path)
    p.add_argument("--out", required=True, type=Path)
    args = p.parse_args()
    if sys.flags.optimize:
        raise RuntimeError("Python -O disables assertions")

    snap = json.loads(args.capture.read_text())
    fields = dict(line.split("=", 1) for line in args.metadata.read_text().splitlines())
    ctx = snap["context_words"]
    assert isinstance(ctx, list) and len(ctx) == 10 and ctx[1] == 0
    assert ctx[3] * 8 == snap["entry_program_bytes"] == args.prepared.stat().st_size
    with args.prepared.open("rb") as f:
        assert hashlib.file_digest(f, "sha256").hexdigest() == snap["entry_program_sha256"]
    assert ctx[9] == snap["work_words"] == 100196
    assert ctx[2] != 0 and ctx[8] != 0
    assert snap["entry_rsp"] % 16 == 8
    raw_words = int(fields["raw_words"])
    assert raw_words > 0 and raw_words & (raw_words - 1) == 0
    assert fields["callback_count"] == "1"
    assert fields["callback_rejected"] == "true"

    source = f'''import Bridge.NativeVm.Entry

namespace P1Observed

/-- Captured argument addresses at one original pinned linked verifier entry. -/
private def ctx : UInt64 := {snap["context_address"]}
private def areas : NativeVm.Entry.Areas := {{
  proof := {ctx[0]}
  program := {ctx[2]}
  work := {ctx[8]}
  workCount := {ctx[9]}
}}
private def n : Nat := {ctx[3]}
private def rawLength : Nat := {raw_words}
private def returnStack : UInt64 := {snap["entry_rsp"]}

/-- Numerically decidable fragments of the real entry's ABI and EntryPre.
    This theorem does not prove memory has the captured bytes or that the
    linked executable matches its modeled instructions. -/
theorem numeric_preconditions :
    NativeVm.Entry.CountsOk areas 0 n ∧
    NativeVm.Entry.AreasOk areas 0 ∧
    NativeVm.Transcript.Fits ctx NativeVm.Entry.ctxWords ∧
    NativeVm.Transcript.Fits areas.program n ∧
    NativeVm.Transcript.Fits areas.work areas.workCount.toNat ∧
    NativeVm.Transcript.Disj ctx NativeVm.Entry.ctxWords areas.program n ∧
    NativeVm.Transcript.Disj ctx NativeVm.Entry.ctxWords areas.work areas.workCount.toNat ∧
    NativeVm.Transcript.Disj areas.program n areas.work areas.workCount.toNat ∧
    ctx ≠ 0 ∧ ctx.toNat % 8 = 0 ∧ returnStack.toNat % 16 = 8 ∧
    areas.proof.toNat < 2 ^ 64 ∧ rawLength < 2 ^ 64 := by
  dsimp [NativeVm.Entry.CountsOk, NativeVm.Entry.AreasOk,
    NativeVm.Transcript.Fits, NativeVm.Transcript.Disj,
    ctx, areas, n, rawLength, returnStack]
  decide +kernel

#print axioms P1Observed.numeric_preconditions

end P1Observed
'''
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(source)
    print("GENERATED: exact upstream numeric memory predicates for one observed machine entry")


if __name__ == "__main__":
    try:
        main()
    except (AssertionError, KeyError, OSError, TypeError, ValueError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
