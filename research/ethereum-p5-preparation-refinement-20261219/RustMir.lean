import IV
import MirData

namespace P55
open MirData
open LeanVM.Protocol LeanVM.Protocol.KeccakHash

-- One record of immediate values, checked separately from the semantic proof.
def ParametersOK : Prop :=
  extra = 2 ∧ stride = 8 ∧ tag = 9 ∧ skipWord = 0 ∧ seed = 0 ∧
  shift = 16 ∧ blockLog = 13 ∧ width = 4

theorem parameters : ParametersOK := by
  unfold ParametersOK
  decide

def rows (ps : List P51.Row) (m : P51.Groups) :=
  (ps.filter (fun p => p.1 != skipWord)).foldl
    (fun a p => a.insert p.1 (a.getD p.1 [] ++ [p.2.toUInt64])) m

theorem rows_eq (ps : List P51.Row) (m : P51.Groups) :
    rows ps m = ps.foldl P51.push m := by
  induction ps generalizing m with
  | nil => rfl
  | cons p ps ih =>
    unfold rows at *
    by_cases h : p.1 = 0 <;> simp [skipWord, h, P51.push, ih]

def pack (xs : List UInt64) :=
  xs.reverse.foldl (fun w p => (w <<< shift) ||| p) seed

theorem pack_eq (xs : List UInt64) : pack xs = P53.pack xs := by rfl

def writeEntry (acc : List UInt64) (e : P52.Entry) :=
  (acc ++ [e.1, e.2.length.toUInt64]) ++ (P53.slices (width - 1) e.2).map pack

theorem entries_eq (es : List P52.Entry) (acc : List UInt64) :
    es.foldl writeEntry acc = acc ++ es.flatMap P53.emit := by
  induction es generalizing acc with
  | nil => simp
  | cons e es ih =>
    rw [List.foldl_cons, ih]
    simp only [writeEntry, P53.emit, P53.encode, List.flatMap_cons, List.append_assoc,
      List.cons_append, List.nil_append]
    rfl

def writeBlock (acc xs : List UInt64) :=
  let members := (rows xs.zipIdx ∅).toList
  let sorted := members.mergeSort (fun a b => a.2.length ≤ b.2.length)
  sorted.foldl writeEntry (acc ++ [sorted.length.toUInt64])

def specBlock := P53.block (fun es => es.mergeSort (fun a b => P52.freq a ≤ P52.freq b))

theorem blocks_eq (bs : List (List UInt64)) (acc : List UInt64) :
    bs.foldl writeBlock acc = acc ++ bs.flatMap specBlock := by
  induction bs generalizing acc with
  | nil => simp
  | cons x xs ih =>
    rw [List.foldl_cons, ih]
    simp only [writeBlock, rows_eq, entries_eq, List.flatMap_cons, List.append_assoc,
      List.cons_append, List.nil_append]
    rfl

def iv (xs : List UInt64) : Digest256 :=
  let w := fun i => if i < xs.length + extra then P54.ivWord xs i else 0
  let state := P54.sponge w (tag + stride * xs.length)
  Vector.ofFn fun i : Fin 4 => LeanVM.Semantics.Keccak.lane state i

theorem iv_eq (xs : List UInt64) : iv xs = P54.digest xs := by rfl

def run (xs : List UInt64) :=
  (P53.slices (2 ^ blockLog - 1) xs).foldl writeBlock
    ((iv xs).toList ++ [xs.length.toUInt64])

theorem refinement (xs : List UInt64) : run xs = NativeVm.Model.prepare xs := by
  unfold run
  rw [blocks_eq, iv_eq, List.append_assoc, ← P54.prepared_eq]
  rfl

#print axioms parameters
#print axioms rows_eq
#print axioms pack_eq
#print axioms entries_eq
#print axioms blocks_eq
#print axioms iv_eq
#print axioms refinement
end P55
