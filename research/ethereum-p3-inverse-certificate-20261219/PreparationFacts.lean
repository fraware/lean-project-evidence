import Bridge.NativeVm.Model.Program.Prepare

/-!
P3: parametric preparation facts and exact reverse-fold packing correspondence.

These results operate over the pinned Lean definition of prepared programs.
The Rust reversed-iterator fold over 64-bit words is faithfully transcribed
as rustStylePack, then proved universally equal to the model's packPositions
on all lists and 64-bit modular arithmetic, including overflow.

This is a proof of the manually transcribed expression, not a verified
translation of the pinned Rust compiler, allocator, BTreeMap, stable sort
or Keccak code.

PreparedParts exposes the two remaining proof obligations that any
concrete producer needs: exact IV and exact canonical sparse-block encoding.
The certificate theorem does not assert that a Python or Rust producer has
discharged either obligation.
-/

namespace P3Preparation

open NativeVm.Model

/-- Native Rust reverses the iterator, folding left over 64-bit words. -/
def rustStylePack (positions : List Nat) : UInt64 :=
  positions.reverse.foldl
    (fun word position => (word <<< 16) ||| position.toUInt64) 0

/-- Generic fold duality, including noncommutative operations. -/
private theorem foldr_reverse_foldl {α β : Type}
    (f : α → β → β) (initial : β) (xs : List α) :
    xs.foldr f initial =
      xs.reverse.foldl (fun acc x => f x acc) initial := by
  induction xs with
  | nil => rfl
  | cons x tail ih =>
      change f x (tail.foldr f initial) =
        (tail.reverse ++ [x]).foldl (fun acc y => f y acc) initial
      rw [List.foldl_append]
      simpa only [List.foldl_cons, List.foldl_nil] using congrArg (f x) ih

/--
Universal correspondence of the two packing loops. No assumption on position
count or word values: both calculations use the same UInt64 wraparound.
-/
theorem pack_positions_matches_rust_fold (positions : List Nat) :
    packPositions positions = rustStylePack positions := by
  simpa only [packPositions, rustStylePack] using
    (foldr_reverse_foldl
      (fun (pos : Nat) (word : UInt64) =>
        (word <<< 16) ||| pos.toUInt64) 0 positions)

/-- The chunk header encodes exactly the distinct nonzero member count. -/
theorem block_header_exact (block : List UInt64) :
    (blockWords block).head? = some (blockMembers block).length.toUInt64 := by
  simp [blockWords]

/-- Every sparse block has at least its count word. -/
theorem block_words_nonempty (block : List UInt64) :
    0 < (blockWords block).length := by
  simp [blockWords]

/--
Typed certificate for exact serialized preparation.
An independent producer must establish both digest_eq and body_eq,
with layout identifying its actual emitted buffer.
-/
structure PreparedParts (raw prepared : List UInt64) : Prop where
  digest : List UInt64
  body : List UInt64
  layout : prepared = digest ++ raw.length.toUInt64 :: body
  digest_eq : digest = (fiatShamirIv raw.toArray).toList
  body_eq :
    body = (chunksOf (2 ^ blockLog) raw).flatMap blockWords

/-- A complete checked certificate justifies the P2 caller identity premise. -/
theorem prepared_parts_sound {raw prepared : List UInt64}
    (h : PreparedParts raw prepared) :
    prepared = NativeVm.Model.prepare raw := by
  rcases h with ⟨digest, body, hLayout, hIV, hBody⟩
  rw [hIV, hBody] at hLayout
  exact hLayout

/-- A binding to a different representation is rejected by the certificate. -/
theorem prepared_parts_reject_mismatch {raw prepared : List UInt64}
    (hMismatch : prepared ≠ NativeVm.Model.prepare raw) :
    ¬ PreparedParts raw prepared := by
  intro certificate
  exact hMismatch (prepared_parts_sound certificate)

end P3Preparation

#print axioms P3Preparation.pack_positions_matches_rust_fold
#print axioms P3Preparation.block_header_exact
#print axioms P3Preparation.block_words_nonempty
#print axioms P3Preparation.prepared_parts_sound
#print axioms P3Preparation.prepared_parts_reject_mismatch
