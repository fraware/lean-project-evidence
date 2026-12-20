import Packing
import NativeRustcVm.Keccak.Words
import IVLayout

namespace P54
open NativeVm.Model Native.Keccak LeanVM.Protocol LeanVM.Protocol.KeccakHash
open NativeRustcVm.Keccak

/-- Literal bytes of leanvm-v1, independently of the two numeric tag constants. -/
def tag : List UInt8 := [108,101,97,110,118,109,45,118,49]

def ext (xs : List UInt64) : Nat → UInt64
  | 0 => 0x31 <<< 56
  | i + 1 => xs.getD i 0

def ivWord (xs : List UInt64) : Nat → UInt64
  | 0 => 0x762d6d766e61656c
  | i + 1 => (ext xs i >>> 56) ||| (ext xs (i+1) <<< 8)

def stream (xs : List UInt64) := (ivWords xs.toArray).toList

theorem tag_exact : wordBytes tagLow ++ [IVLayout.topByte (tagLast <<< 56)] = tag := by
  decide

theorem stream_length (xs : List UInt64) : (stream xs).length = xs.length + 2 := by
  simp [stream, ivWords]
  omega

private theorem trailing (xs : List UInt64) (i : Nat) :
    (xs ++ [0]).getD i 0 = xs.getD i 0 := by
  induction xs generalizing i with
  | nil => cases i <;> simp [List.getD_eq_getElem?_getD]
  | cons a xs ih =>
    cases i with
    | zero => rfl
    | succ i => exact ih i

private theorem ext_eq (xs : List UInt64) (i : Nat) :
    ext xs i = ((tagLast <<< 56) :: (xs ++ [0])).getD i 0 := by
  cases i with
  | zero => rfl
  | succ i => exact (trailing xs i).symm

theorem callback (xs : List UInt64) (i : Nat) :
    (if i < xs.length + 2 then ivWord xs i else 0) = (stream xs).getD i 0 := by
  split
  next hi =>
    rw [stream, IVLayout.ivWords_toList, List.toList_toArray]
    cases i with
    | zero => rfl
    | succ i =>
      let es := (tagLast <<< 56) :: (xs ++ [0])
      have he : es.length = xs.length + 1 + 1 := by simp [es]
      change ivWord xs (i+1) = (List.zipWith IVLayout.shiftWord es es.tail).getD i 0
      rw [← IVLayout.range_map_getD he, ivWord, ext_eq, ext_eq]
      have h : i < xs.length + 1 := by omega
      simp [List.getD_eq_getElem?_getD, h, es]
  next hi =>
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_none (by rw [stream_length]; omega)]
    rfl

theorem stream_bytes (xs : List UInt64) :
    wordsBytes (stream xs) = (tag ++ wordsBytes xs) ++ List.replicate 7 0 := by
  rw [stream, IVLayout.ivWords_toList, List.toList_toArray, wordsBytes, List.flatMap_cons,
    ← wordsBytes, IVLayout.wordsBytes_shift, ← tag_exact]
  simp

theorem live_length (xs : List UInt64) :
    (tag ++ wordsBytes xs).length = 9 + 8 * xs.length := by
  rw [List.length_append, Native.Keccak.Proof.length_wordsBytes]
  rfl

theorem held (xs : List UInt64) : HoldsBytes (stream xs) (9 + 8 * xs.length) := by
  constructor
  · rw [stream_length]; omega
  · rw [stream_bytes, ← live_length xs, List.drop_left]
    intro b hb
    exact (List.mem_replicate.mp hb).2

def digest (xs : List UInt64) : Digest256 :=
  keccak256Words (xs.length + 2) (9 + 8 * xs.length) (ivWord xs)

theorem digest_bytes (xs : List UInt64) : digest xs = keccak256 (tag ++ wordsBytes xs) := by
  rw [digest, keccak256Words_eq (held xs) (callback xs), stream_bytes,
    ← live_length xs, List.take_left]

theorem digest_eq (xs : List UInt64) : digest xs = fiatShamirIv xs.toArray := by
  rw [digest, keccak256Words_eq (held xs) (callback xs), fiatShamirIv, List.size_toArray]
  rfl

theorem arithmetic (n : Nat) (h : n ≤ 2 ^ 34) :
    n + 2 < 2 ^ 64 ∧ 9 + 8*n < 2 ^ 63 ∧
    17 * ((9 + 8*n) / 136) + 16 < 2 ^ 64 ∧
    (9 + 8*n) % 136 % 8 = 1 ∧ (9 + 8*n) % 136 / 8 < 17 := by
  omega

def prepared (xs : List UInt64) :=
  (digest xs).toList ++ xs.length.toUInt64 ::
    (P53.slices 8191 xs).flatMap (P53.block (fun es => es.mergeSort (fun a b => P52.freq a ≤ P52.freq b)))

theorem prepared_eq (xs : List UInt64) : prepared xs = prepare xs := by
  rw [prepared, digest_eq]
  exact P53.candidate_eq xs

end P54
#print axioms P54.tag_exact
#print axioms P54.stream_length
#print axioms P54.callback
#print axioms P54.stream_bytes
#print axioms P54.live_length
#print axioms P54.held
#print axioms P54.digest_bytes
#print axioms P54.digest_eq
#print axioms P54.arithmetic
#print axioms P54.prepared_eq
