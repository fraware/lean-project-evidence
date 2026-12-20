import RustMir
import Printed

namespace P56

-- Immutable references are represented by their referents in this fragment.
structure Ref (α : Type) where
  val : α

abbrev W := UInt64
abbrev Words := List W
abbrev Context := Ref Words × Nat
abbrev Item := Ref (Nat × Ref W)
abbrev Args := W × Ref W

-- Only immediates and opcodes exercised by the six compiled builds.
-- 'true' selects the alternate instruction. An edge carries its live values.
inductive Op : Type → Type → Type 1 where
  | capture : Op Context (Words × Nat)
  | callback : Op (Words × Nat) W
  | project : Op Item (Ref W)
  | readRef : Op (Ref W) W
  | neq (one : Bool) : Op W Bool
  | borrowVec : Op (Ref P52.Entry) (Ref Words)
  | length : Op (Ref Words) Nat
  | iter : Op (Ref Words) Words
  | rev : Op Words Words
  | fold (one : Bool) : Op Words W
  | loadPair : Op Args (W × W)
  | shl (short : Bool) : Op (W × W) (W × W)
  | combine (useXor : Bool) : Op (W × W) W

variable {α β : Type}

def emit : Op α β → List String
  | .capture => ["fn prepare::{closure#0}(_1: &{closure@src/program.rs:133:78: 133:81}, _2: usize) -> u64 {","    debug k => _2;","    debug bytecode => (*((*_1).0: &[u64]));","    let mut _0: u64;","    let mut _3: &[u64];","","    bb0: {","        _3 = no_retag copy ((*_1).0: &[u64]);"]
  | .callback => ["        _0 = iv_word(copy _3, copy _2) -> [return: bb1, unwind continue];","    }","","    bb1: {","        return;","    }","}"]
  | .project => ["fn prepare::{closure#1}(_1: &mut {closure@src/program.rs:137:66: 137:79}, _2: &(usize, &u64)) -> bool {","    let mut _0: bool;","    let _3: u64;","    let mut _4: &u64;","    scope 1 {","        debug word => _3;","    }","","    bb0: {","        _4 = no_retag copy ((*_2).1: &u64);"]
  | .readRef => ["        _3 = copy (*_4);"]
  | .neq false => ["        _0 = Ne(copy _3, const 0_u64);","        return;","    }","}"]
  | .neq true => ["        _0 = Ne(copy _3, const 1_u64);","        return;","    }","}"]
  | .borrowVec => ["fn prepare::{closure#2}(_1: &mut {closure@src/program.rs:141:29: 141:38}, _2: &(u64, Vec<u64>)) -> usize {","    let mut _0: usize;","    let _3: &alloc::vec::Vec<u64>;","    scope 1 {","        debug at => _3;","    }","","    bb0: {","        _3 = &((*_2).1: alloc::vec::Vec<u64>);"]
  | .length => ["        _0 = Vec::<u64>::len(copy _3) -> [return: bb1, unwind continue];","    }","","    bb1: {","        return;","    }","}"]
  | .iter => ["fn prepare::{closure#3}(_1: &mut {closure@src/program.rs:145:55: 145:61}, _2: &[u64]) -> u64 {","    debug four => _2;","    let mut _0: u64;","    let mut _3: core::iter::Rev<core::slice::Iter<'_, u64>>;","    let mut _4: core::slice::Iter<'_, u64>;","","    bb0: {","        _4 = core::slice::<impl [u64]>::iter(copy _2) -> [return: bb1, unwind continue];","    }","","    bb1: {"]
  | .rev => ["        _3 = <core::slice::Iter<'_, u64> as Iterator>::rev(move _4) -> [return: bb2, unwind continue];","    }","","    bb2: {"]
  | .fold false => ["        _0 = <Rev<core::slice::Iter<'_, u64>> as Iterator>::fold::<u64, {closure@src/program.rs:145:88: 145:95}>(move _3, const 0_u64, const ZeroSized: {closure@src/program.rs:145:88: 145:95}) -> [return: bb3, unwind continue];","    }","","    bb3: {","        return;","    }","}"]
  | .fold true => ["        _0 = <Rev<core::slice::Iter<'_, u64>> as Iterator>::fold::<u64, {closure@src/program.rs:145:88: 145:95}>(move _3, const 1_u64, const ZeroSized: {closure@src/program.rs:145:88: 145:95}) -> [return: bb3, unwind continue];","    }","","    bb3: {","        return;","    }","}"]
  | .loadPair => ["fn prepare::{closure#3}::{closure#0}(_1: &mut {closure@src/program.rs:145:88: 145:95}, _2: u64, _3: &u64) -> u64 {","    debug w => _2;","    let mut _0: u64;","    let _4: u64;","    let mut _5: u64;","    scope 1 {","        debug p => _4;","    }","","    bb0: {","        _4 = copy (*_3);"]
  | .shl false => ["        _5 = Shl(copy _2, const 16_i32);"]
  | .shl true => ["        _5 = Shl(copy _2, const 15_i32);"]
  | .combine false => ["        _0 = BitOr(move _5, copy _4);","        return;","    }","}"]
  | .combine true => ["        _0 = BitXor(move _5, copy _4);","        return;","    }","}"]

-- The nested closure supplied to Iterator::fold is a parameter of the semantics.
def step (f : W → W → W) : Op α β → α → β
  | .capture, (xs, k) => (xs.val, k)
  | .callback, (xs, k) => P54.ivWord xs k
  | .project, p => p.val.2
  | .readRef, p => p.val
  | .neq one, x => x != (if one then 1 else 0)
  | .borrowVec, e => ⟨e.val.2⟩
  | .length, v => v.val.length
  | .iter, v => v.val
  | .rev, xs => xs.reverse
  | .fold one, xs => xs.foldl f (if one then 1 else 0)
  | .loadPair, (w, p) => (w, p.val)
  | .shl short, (w, p) => (w <<< (if short then (15 : W) else 16), p)
  | .combine useXor, (w, p) => if useXor then w ^^^ p else w ||| p

inductive Path : Type → Type → Type 1 where
  | done {a : Type} : Path a a
  | next {a b c : Type} : Op a b → Path b c → Path a c

def render : {a b : Type} → Path a b → List String
  | _, _, .done => []
  | _, _, .next op rest => emit op ++ render rest

def eval (f : W → W → W) : {a b : Type} → Path a b → a → b
  | _, _, .done, x => x
  | _, _, .next op rest, x => eval f rest (step f op x)

-- Execution consumes exactly the printed lines on each edge.
inductive Executes (f : W → W → W) :
    {a b : Type} → List String → a → b → Prop where
  | done {a : Type} (x : a) : Executes f [] x x
  | next {a b c : Type} (op : Op a b) (x : a) {lines : List String} {y : c} :
      Executes f lines (step f op x) y → Executes f (emit op ++ lines) x y

theorem sound (f : W → W → W) (p : Path α β) (x : α) :
    Executes f (render p) x (eval f p x) := by
  induction p with
  | done => exact .done x
  | next op rest ih => exact .next op x (ih _)

def callback : Path Context W := .next .capture (.next .callback .done)
def predicate (one : Bool) : Path Item Bool :=
  .next .project (.next .readRef (.next (.neq one) .done))
def key : Path (Ref P52.Entry) Nat := .next .borrowVec (.next .length .done)
def outer (one : Bool) : Path (Ref Words) W :=
  .next .iter (.next .rev (.next (.fold one) .done))
def inner (short useXor : Bool) : Path Args W :=
  .next .loadPair (.next (.shl short) (.next (.combine useXor) .done))

def listing (one seed short useXor : Bool) :=
  render callback ++ render (predicate one) ++ render key ++
    render (outer seed) ++ render (inner short useXor)

theorem original : Printed.original = listing false false false false := by rfl
theorem controls :
    Printed.shift = listing false false true false ∧
    Printed.skipWord = listing true false false false ∧
    Printed.seed = listing false true false false ∧
    Printed.xor = listing false false false true ∧
    Printed.tag = Printed.original := by
  exact ⟨rfl, rfl, rfl, rfl, rfl⟩

def unusedFold : W → W → W := fun w _ => w
def combine (short useXor : Bool) (w p : W) :=
  eval unusedFold (inner short useXor) (w, ⟨p⟩)
def pack (xs : Words) := eval (combine false false) (outer false) ⟨xs⟩

theorem packed (xs : Words) : pack xs = P53.pack xs := by rfl

theorem equivalent (xs : Words) (h : P53.Fits16 xs) :
    eval (combine false true) (outer false) ⟨xs⟩ = pack xs :=
  P55.xor_pack xs h

theorem witnesses :
    eval unusedFold (predicate true) ⟨(0, ⟨0⟩)⟩ ≠
      eval unusedFold (predicate false) ⟨(0, ⟨0⟩)⟩ ∧
    combine true false 1 0 ≠ combine false false 1 0 ∧
    eval (combine false false) (outer true) ⟨[0]⟩ ≠ pack [0] := by
  decide

-- Supply every closure to the enclosing preparation loops.
def prepare (cb : Path Context W) (pred : Path Item Bool)
    (sortKey : Path (Ref P52.Entry) Nat) (chunk : Path (Ref Words) W)
    (lane : Path Args W) (xs : Words) :=
  let push := fun (w p : W) => eval unusedFold lane (w, ⟨p⟩)
  let encode := fun ps => eval push chunk ⟨ps⟩
  let write := fun (acc : Words) (e : P52.Entry) =>
    (acc ++ [e.1, e.2.length.toUInt64]) ++ (P53.slices (MirData.width - 1) e.2).map encode
  let freq := fun e => eval unusedFold sortKey ⟨e⟩
  let keep := fun (p : P51.Row) => eval unusedFold pred ⟨(p.2, ⟨p.1⟩)⟩
  let block := fun (acc ys : Words) =>
    let members : P51.Groups := (ys.zipIdx.filter keep).foldl
      (fun (a : P51.Groups) p => a.insert p.1 (a.getD p.1 [] ++ [p.2.toUInt64])) ∅
    let sorted := members.toList.mergeSort (fun a b => decide (freq a ≤ freq b))
    sorted.foldl write (acc ++ [sorted.length.toUInt64])
  let word := fun i => if i < xs.length + MirData.extra
    then eval unusedFold cb (⟨xs⟩, i) else 0
  let state := P54.sponge word (MirData.tag + MirData.stride * xs.length)
  let digest := Vector.ofFn fun i : Fin 4 => LeanVM.Semantics.Keccak.lane state i
  (P53.slices (2 ^ MirData.blockLog - 1) xs).foldl block
    (digest.toList ++ [xs.length.toUInt64])

theorem refinement (xs : Words) :
    prepare callback (predicate false) key (outer false) (inner false false) xs =
      NativeVm.Model.prepare xs := P55.refinement xs

theorem certified :
    ∃ (cb : Path Context W) (pred : Path Item Bool) (k : Path (Ref P52.Entry) Nat)
      (chunk : Path (Ref Words) W) (lane : Path Args W),
      Printed.original = render cb ++ render pred ++ render k ++ render chunk ++ render lane ∧
      ∀ xs, prepare cb pred k chunk lane xs = NativeVm.Model.prepare xs :=
  ⟨callback, predicate false, key, outer false, inner false false, original, refinement⟩

#print axioms sound
#print axioms original
#print axioms controls
#print axioms packed
#print axioms equivalent
#print axioms witnesses
#print axioms refinement
#print axioms certified
end P56
