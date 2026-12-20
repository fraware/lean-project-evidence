import Packing
import NativeRustcVm.Keccak.Words
import IVLayout


namespace P54.Scalar
open LeanVM.Semantics LeanVM.Semantics.Keccak LeanVM.Parameters

-- Generated from the pinned data.rs tables. CI also checks source equality.
def rc : List UInt64 := [0x0000000000000001, 0x0000000000008082, 0x800000000000808a, 0x8000000080008000, 0x000000000000808b, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009, 0x000000000000008a, 0x0000000000000088, 0x0000000080008009, 0x000000008000000a, 0x000000008000808b, 0x800000000000008b, 0x8000000000008089, 0x8000000000008003, 0x8000000000008002, 0x8000000000000080, 0x000000000000800a, 0x800000008000000a, 0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008]
def rho : List Nat := [0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14]

theorem tables : rc = keccakRC ∧ rho = keccakRho := by decide

def pi (i : Nat) := i / 5 + 5 * ((2 * (i % 5) + 3 * (i / 5)) % 5)

theorem index_safe (i : Nat) (h : i < 25) : pi i < 25 := by
  unfold pi
  omega

/-- Scalar column deltas, with each updated lane computed from the prior state. -/
def linearStep (a : KeccakState) : KeccakState :=
  let c : Vector UInt64 5 := Vector.ofFn fun x =>
    lane a x ^^^ lane a (x + 5) ^^^ lane a (x + 10) ^^^ lane a (x + 15) ^^^ lane a (x + 20)
  let col := fun x => c.toArray.getD x 0
  let d := fun x : Nat => col ((x + 4) % 5) ^^^ rot (col ((x + 1) % 5)) 1
  let t : KeccakState := Vector.ofFn fun i => lane a i ^^^ d (i.val % 5)
  (List.range 25).foldl
    (fun b i => b.setIfInBounds (pi i) (rot (lane t i) (rho.getD i 0)))
    (Vector.replicate 25 0)

private theorem mod_add (i j : Nat) : (i % 5 + j) % 5 = (i + j) % 5 := by omega

theorem linear_eq (a : KeccakState) : linearStep a = linear a := by
  simp only [linearStep, linear, mod_add, tables.2, UInt64.xor_assoc, pi, keccakPi]

def scalarRound (a : KeccakState) (r : UInt64) : KeccakState :=
  let b := linearStep a
  let z : KeccakState := Vector.ofFn fun i =>
    let x := i.val % 5
    let row := 5 * (i.val / 5)
    lane b i ^^^ (~~~ lane b (row + (x+1) % 5) &&& lane b (row + (x+2) % 5))
  z.setIfInBounds 0 (lane z 0 ^^^ r)

theorem round_eq (a : KeccakState) (r : UInt64) : scalarRound a r = round a r := by
  have row (i : Nat) : 5 * (i / 5) = i - i % 5 := by omega
  simp only [scalarRound, linear_eq, LeanVM.Semantics.Keccak.round, mod_add, row]

def permute (a : KeccakState) := rc.foldl scalarRound a

theorem permute_eq : permute = keccakF1600 := by
  have hr : scalarRound = round := funext fun a => funext (round_eq a)
  funext a
  rw [permute, tables.1, hr]
  rfl

end P54.Scalar

namespace P54
open NativeVm.Model Native.Keccak LeanVM.Protocol LeanVM.Protocol.KeccakHash
open NativeRustcVm.Keccak

/-- Literal bytes of leanvm-v1, independently of the two numeric tag constants. -/
def tag : List UInt8 := [108,101,97,110,118,109,45,118,49]

def ext (xs : List UInt64) : Nat → UInt64
  | 0 => (0x31 : UInt64) <<< 56
  | i + 1 => xs.getD i 0

def ivWord (xs : List UInt64) : Nat → UInt64
  | 0 => 0x762d6d766e61656c
  | i + 1 => (ext xs i >>> 56) ||| (ext xs (i+1) <<< 8)

def stream (xs : List UInt64) := (ivWords xs.toArray).toList

theorem tag_exact : wordBytes tagLow ++ [IVLayout.topByte (tagLast <<< 56)] = tag := by
  decide

theorem stream_length (xs : List UInt64) : (stream xs).length = xs.length + 2 := by
  simp [stream, ivWords]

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

open LeanVM.Semantics Native.Keccak.Proof

def blocks (w : Nat → UInt64) : Nat → KeccakState
  | 0 => Vector.replicate 25 0
  | n+1 => Scalar.permute (xorRate (blocks w n) (fun k => w (17*n+k)))

theorem blocks_eq (w : Nat → UInt64) (n : Nat) : blocks w n = wordBlocks w n := by
  induction n with
  | zero => rfl
  | succ n ih => rw [blocks, wordBlocks, ih, Scalar.permute_eq]

def pad (len k : Nat) : UInt64 :=
  let tail := len % 136
  (if k = (tail / 8) % 17 then 1 <<< (8 * (tail % 8)).toUInt64 else 0) ^^^
    (if k = 16 then (0x80 : UInt64) <<< 56 else 0)

theorem pad_eq (len k : Nat) : pad len k = padLane len k := by
  simp only [pad, padLane]
  rw [Nat.mod_eq_of_lt (by omega : len % 136 / 8 < 17)]
  rfl

def sponge (w : Nat → UInt64) (len : Nat) :=
  Scalar.permute (xorRate (blocks w (len / 136))
    (fun k => w (17 * (len / 136) + k) ^^^ pad len k))

theorem sponge_eq (w : Nat → UInt64) (len : Nat) : sponge w len = finalState w len := by
  simp only [sponge, Scalar.permute_eq, blocks_eq, pad_eq, finalState]

def digest (xs : List UInt64) : Digest256 :=
  let w := fun i => if i < xs.length + 2 then ivWord xs i else 0
  let state := sponge w (9 + 8 * xs.length)
  Vector.ofFn fun i : Fin 4 => LeanVM.Semantics.Keccak.lane state i

theorem digest_words (xs : List UInt64) :
    digest xs = keccak256Words (xs.length + 2) (9 + 8 * xs.length) (ivWord xs) := by
  simp only [digest, sponge_eq, keccak256Words]

theorem digest_bytes (xs : List UInt64) : digest xs = keccak256 (tag ++ wordsBytes xs) := by
  rw [digest_words, keccak256Words_eq (held xs) (callback xs), stream_bytes,
    ← live_length xs, List.take_left]

theorem digest_eq (xs : List UInt64) : digest xs = fiatShamirIv xs.toArray := by
  rw [digest_words, keccak256Words_eq (held xs) (callback xs), fiatShamirIv, List.size_toArray]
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
#print axioms P54.Scalar.tables
#print axioms P54.Scalar.index_safe
#print axioms P54.Scalar.linear_eq
#print axioms P54.Scalar.round_eq
#print axioms P54.Scalar.permute_eq
#print axioms P54.blocks_eq
#print axioms P54.pad_eq
#print axioms P54.sponge_eq
#print axioms P54.digest_words
