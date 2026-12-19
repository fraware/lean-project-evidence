#!/usr/bin/env python3
"""Generate a small Lean kernel-checking obligation from independently captured Rust words.

The program is independently selected as a specified LeanISA XOR instruction.
The expected prepared words are sourced from the Rust harness, not from Lean.
Lean certifies program images, program distinction and a general conditional preparation composition; concrete Rust/Lean payload and IV equalities are empirical, not kernel-certified.
universal Rust-to-Lean refinement or correctness of any physical capture.
"""
from __future__ import annotations

import argparse
from pathlib import Path
import struct


def read_words(path: Path) -> list[int]:
    buf = path.read_bytes()
    if len(buf) % 8:
        raise ValueError(f'not a word array: {path}')
    return list(struct.unpack(f'<{len(buf)//8}Q', buf))


def lean_words(words: list[int]) -> str:
    return '[' + ', '.join(str(x) for x in words) + ']'


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--fixtures', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True)
    args = p.parse_args()
    a = read_words(args.fixtures / 'A-n1.raw.u64')
    b = read_words(args.fixtures / 'B-n1.raw.u64')
    pa = read_words(args.fixtures / 'A-n1.prep.u64')
    pb = read_words(args.fixtures / 'B-n1.prep.u64')
    assert len(a) == len(b) == 16 and len(pa) >= 5 and len(pb) >= 5
    assert a == [0, 0, 0, 1, 1, 7, 13, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    assert b == [0, 0, 0, 1, 2, 7, 13, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    assert pa != pb
    source = f'''import Spec.LeanIsa
import Bridge.NativeVm.Model.Program.Prepare

set_option maxRecDepth 16384
set_option maxHeartbeats 0

namespace PreparationWitness

open LeanVM.Parameters LeanVM.Semantics

private def guestA : LeanIsaProgram where
  logSize := 0
  logSize_le := by decide
  instructions := fun _ => .xor (K.ofBits 1) (K.ofBits 7) (K.ofBits 13)

private def guestB : LeanIsaProgram where
  logSize := 0
  logSize_le := by decide
  instructions := fun _ => .xor (K.ofBits 2) (K.ofBits 7) (K.ofBits 13)

private def rawA : List UInt64 := {lean_words(a)}
private def rawB : List UInt64 := {lean_words(b)}
private def rustPreparedA : List UInt64 := {lean_words(pa)}
private def rustPreparedB : List UInt64 := {lean_words(pb)}

/-- Both independently selected program encodings are actual LeanISA images. -/
theorem guestA_encoding : LeanVM.bytecodeWords guestA = rawA.map K.ofLane := by decide +kernel
theorem guestB_encoding : LeanVM.bytecodeWords guestB = rawB.map K.ofLane := by decide +kernel

/-- Exact post-IV representation constructed by the formal model. -/
private def modelTail (words : List UInt64) : List UInt64 :=
  words.length.toUInt64 ::
    (NativeVm.Model.chunksOf (2 ^ NativeVm.Model.blockLog) words).flatMap NativeVm.Model.blockWords

/-- General, kernel-checked sufficiency of the exact IV and payload obligations.
    These premises must be proved separately for any concrete Rust buffer. -/
theorem prepare_eq_of_parts (raw expected : List UInt64)
    (hIV : (NativeVm.Model.fiatShamirIv raw.toArray).toList = expected.take 4)
    (hTail : modelTail raw = expected.drop 4) :
    NativeVm.Model.prepare raw = expected := by
  change (NativeVm.Model.fiatShamirIv raw.toArray).toList ++ modelTail raw = expected
  rw [hIV, hTail]
  exact List.take_append_drop 4 expected

/-- For guest A, equality to Rust bytes is conditional on both open premises. -/
theorem fixtureA_matches_model_given_parts
    (hIV : (NativeVm.Model.fiatShamirIv rawA.toArray).toList = rustPreparedA.take 4)
    (hTail : modelTail rawA = rustPreparedA.drop 4) :
    NativeVm.Model.prepare rawA = rustPreparedA :=
  prepare_eq_of_parts rawA rustPreparedA hIV hTail

/-- For guest B, equality to Rust bytes is conditional on both open premises. -/
theorem fixtureB_matches_model_given_parts
    (hIV : (NativeVm.Model.fiatShamirIv rawB.toArray).toList = rustPreparedB.take 4)
    (hTail : modelTail rawB = rustPreparedB.drop 4) :
    NativeVm.Model.prepare rawB = rustPreparedB :=
  prepare_eq_of_parts rawB rustPreparedB hIV hTail

/-- Wrong, independently valid guest is rejected by exact preparation identity. -/
theorem cross_guest_mismatch :
    NativeVm.Model.prepare rawA ≠ rustPreparedB := by decide +kernel

#print axioms PreparationWitness.guestA_encoding
#print axioms PreparationWitness.guestB_encoding
#print axioms PreparationWitness.prepare_eq_of_parts
#print axioms PreparationWitness.fixtureA_matches_model_given_parts
#print axioms PreparationWitness.fixtureB_matches_model_given_parts
#print axioms PreparationWitness.cross_guest_mismatch

end PreparationWitness
'''
    args.out.parent.mkdir(parents=True, exist_ok=True)
    args.out.write_text(source)
    print(f'Generated {args.out} from distinct captured 16-word admitted guests')


if __name__ == '__main__':
    main()
