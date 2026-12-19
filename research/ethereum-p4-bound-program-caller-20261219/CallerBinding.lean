import Bridge.NativeVm.Entry
import Bridge.NativeVm.Model.Program.Prepare

/-!
P4: from a caller-owned slice identity guard to a *memory-level* program
identity obligation.

This file proves the missing extensional step: two 64-bit word lists of the
same length observed from the same byte memory and base address must be equal.
The theorem instantiates that fact with NativeVm.Entry.EntryPre's actual
programWords predicate. It provides the exact hIdentity input to the P2
caller-composition theorem given a complete constructor-memory witness.

It does NOT prove the runtime Rust std::ptr::eq implementation, the Rust
OnceLock's cache publication, compiler semantics or that a physical GDB
memory snapshot is a Lean Mem 64. Those are explicit interface assumptions.
-/

namespace P4CallerBinding

open NativeRustcVm NativeVm.Transcript

/--
A unique word sequence is determined by one byte memory, base address and
length. This theorem uses the same wordView as the upstream native EntryPre.
It works for all buffers, including empty ones, and any 64-bit base address.
-/
theorem same_range_same_words
    (mem : Mem 64) (base : UInt64)
    (expected observed : List UInt64)
    (hLength : expected.length = observed.length)
    (hExpected : ∀ i (hi : i < expected.length),
      wordView mem (wd base i) = some expected[i])
    (hObserved : ∀ i (hi : i < observed.length),
      wordView mem (wd base i) = some observed[i]) :
    expected = observed := by
  apply List.ext_get
  · exact hLength
  · intro i hExpectedBound hObservedBound
    exact Option.some.inj
      ((hExpected i hExpectedBound).symm.trans (hObserved i hObservedBound))

/--
An actual caller memory satisfying EntryPre and holding the canonical
preparation at the same program pointer already establishes the P2
"observedWords = prepare intendedBytecode" premise.

The model-computation equality is encoded in hCanonical: this theorem does
NOT assume that equal IVs or equal lengths imply equal preparation.
-/
theorem entry_program_is_canonical
    (mem : Mem 64)
    (ctx : UInt64)
    (areas : NativeVm.Entry.Areas)
    (proof : List UInt8)
    (observedWords intendedBytecode : List UInt64)
    (pub : Vector UInt64 4)
    (hEntry : NativeVm.Entry.EntryPre mem ctx areas proof observedWords pub)
    (hLength :
      (NativeVm.Model.prepare intendedBytecode).length = observedWords.length)
    (hCanonical :
      ∀ i (hi : i < (NativeVm.Model.prepare intendedBytecode).length),
        wordView mem (wd areas.program i) =
          some (NativeVm.Model.prepare intendedBytecode)[i]) :
    observedWords = NativeVm.Model.prepare intendedBytecode := by
  have heq : NativeVm.Model.prepare intendedBytecode = observedWords :=
    same_range_same_words mem areas.program
      (NativeVm.Model.prepare intendedBytecode) observedWords hLength
      hCanonical hEntry.programWords
  exact heq.symm

/--
For the genuine guest's maximum stacked program size, the source expression
(n + 2) and the nine-byte domain-separated Keccak input (9 + 8*n)
fit in a 64-bit usize, with the input also fitting in signed pointer space.
The admitted LeanISA program bound used here is an EXPLICIT hypothesis; no
unchecked caller input is claimed to satisfy it.
-/
theorem admitted_length_arithmetic_safe
    (n : Nat) (h : n ≤ 2 ^ 34) :
    n + 2 < 2 ^ 64 ∧
    9 + 8 * n < 2 ^ 64 ∧
    9 + 8 * n < 2 ^ 63 := by
  omega

end P4CallerBinding

#print axioms P4CallerBinding.same_range_same_words
#print axioms P4CallerBinding.entry_program_is_canonical
#print axioms P4CallerBinding.admitted_length_arithmetic_safe
