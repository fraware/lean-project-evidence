import TypedMir
import Caller
import Expected

namespace P57
open P56 (Words W)
open P52 (Entry)

-- Normal edges only. Switch arms are indexed by the Option discriminant.
abbrev Graph := Nat → List Nat

def chain (g : Graph) : List Nat → Bool
  | a :: b :: rest => (g a == [b]) && chain g (b :: rest)
  | _ => true

def routes (g : Graph) : Bool :=
  chain g [0,1,2,3,4,5,6,7] && (g 7 == [10,9,8]) &&
  (g 8 == []) && (g 10 == []) && chain g [9,11,12,13,14,15,16,17] &&
  (g 17 == [19,18,8]) && chain g [18,20,21,48,16] &&
  chain g [19,22,23,24,25,26,27,28,29,30] && (g 30 == [32,31,8]) &&
  chain g [31,33,34,35,36,37,38,29] && chain g [32,39,6]

theorem graph_ok : routes Caller.edges = true := by decide

-- bb0 uses 64-bit wrapping arithmetic with overflow checks disabled.
def args (n : Nat) :=
  ((n + MirData.extra) % 2^64,
   (MirData.tag + (MirData.stride * n) % 2^64) % 2^64)

theorem exact_args (n : Nat) (h : n ≤ 2^34) :
    args n = (n + 2, 9 + 8*n) ∧ n < 2^64 ∧ 8*n < 2^64 ∧ 9 + 8*n < 2^63 := by
  obtain ⟨hw, hb, _⟩ := P54.arithmetic n h
  have hm : 8*n < 2^64 := by omega
  unfold args MirData.extra MirData.tag MirData.stride
  rw [Nat.mod_eq_of_lt hw, Nat.mod_eq_of_lt hm, Nat.mod_eq_of_lt (show 9 + 8*n < 2^64 by omega)]
  exact ⟨rfl, by omega, hm, hb⟩

def header (xs : Words) :=
  let a := args xs.length
  let word := fun i => if i < a.1 then P56.eval P56.unusedFold P56.callback (⟨xs⟩, i) else 0
  let state := P54.sponge word a.2
  let digest := Vector.ofFn fun i : Fin 4 => LeanVM.Semantics.Keccak.lane state i
  digest.toList ++ [xs.length.toUInt64]

theorem header_eq (xs : Words) (h : xs.length ≤ 2^34) :
    header xs = (P55.iv xs).toList ++ [xs.length.toUInt64] := by
  unfold header
  rw [(exact_args xs.length h).1]
  rfl

def filtered (xs : Words) :=
  xs.zipIdx.filter (fun p =>
    P56.eval P56.unusedFold (P56.predicate false) ⟨(p.2, ⟨p.1⟩)⟩)

def insertRow (m : P51.Groups) (p : P51.Row) :=
  m.insert p.1 (m.getD p.1 [] ++ [p.2.toUInt64])

theorem grouping (xs : Words) :
    (filtered xs).foldl insertRow ∅ = P51.collect xs :=
  P55.rows_eq xs.zipIdx ∅

def key (e : Entry) := P56.eval P56.unusedFold P56.key ⟨e⟩
def ordered (m : P51.Groups) :=
  m.toList.mergeSort (fun a b => decide (key a ≤ key b))

theorem stable (m : P51.Groups) : P52.Stable P52.freq m.toList (ordered m) :=
  P52.reference_stable P52.freq m.toList

theorem ties (xs : Words) (n : Nat) :
    ((ordered (P51.collect xs)).filter (fun e => key e == n)).Pairwise
      (fun a b => a.1 < b.1) :=
  P52.ascending_ties xs _ (stable _) n

def appendEntry (out : Words) (e : Entry) :=
  (out ++ [e.1, e.2.length.toUInt64]) ++ (P53.slices (MirData.width - 1) e.2).map P56.pack

def emitGroup (out : Words) (m : P51.Groups) :=
  let es := ordered m
  es.foldl appendEntry (out ++ [es.length.toUInt64])

def emitBlock (out xs : Words) :=
  emitGroup out ((filtered xs).foldl insertRow ∅)

theorem suffix_eq (out : Words) (bs : List Words) :
    bs.foldl emitBlock out = out ++ bs.flatMap P55.specBlock :=
  P55.blocks_eq bs out

-- Cut points at entry, each iterator, and the normal return. Each step
-- summarizes the intervening successful basic blocks in routes.
inductive State where
  | start (xs : Words)
  | blocks (bs : List Words) (out : Words)
  | rows (bs : List Words) (ps : List P51.Row) (m : P51.Groups) (out : Words)
  | entries (bs : List Words) (es : List Entry) (out : Words)
  | done (out : Words)
  | fault

def chunks (xs : Words) := P53.slices (2 ^ MirData.blockLog - 1) xs

def tick : State → State
  | .start xs => if routes Caller.edges then .blocks (chunks xs) (header xs) else .fault
  | .blocks [] out => .done out
  | .blocks (b :: bs) out => .rows bs (filtered b) ∅ out
  | .rows bs (p :: ps) m out => .rows bs ps (insertRow m p) out
  | .rows bs [] m out =>
    let es := ordered m
    .entries bs es (out ++ [es.length.toUInt64])
  | .entries bs (e :: es) out => .entries bs es (appendEntry out e)
  | .entries bs [] out => .blocks bs out
  | .done out => .done out
  | .fault => .fault

def advance : Nat → State → State
  | 0, s => s
  | n+1, s => advance n (tick s)

def Returns (s : State) (out : Words) := ∃ n, advance n s = .done out

theorem before {s : State} {out : Words} (h : Returns (tick s) out) : Returns s out := by
  obtain ⟨n, hn⟩ := h
  exact ⟨n+1, hn⟩

theorem entries (bs : List Words) (es : List Entry) (out result : Words)
    (h : Returns (.blocks bs (es.foldl appendEntry out)) result) :
    Returns (.entries bs es out) result := by
  induction es generalizing out with
  | nil => exact before h
  | cons e es ih => exact before (ih _ h)

theorem rows (bs : List Words) (ps : List P51.Row) (m : P51.Groups) (out result : Words)
    (h : Returns (.blocks bs (emitGroup out (ps.foldl insertRow m))) result) :
    Returns (.rows bs ps m out) result := by
  induction ps generalizing m with
  | nil => exact before (entries bs (ordered m) (out ++ [(ordered m).length.toUInt64]) result h)
  | cons p ps ih => exact before (ih _ h)

theorem blocks (bs : List Words) (out : Words) :
    Returns (.blocks bs out) (bs.foldl emitBlock out) := by
  induction bs generalizing out with
  | nil => exact ⟨1, rfl⟩
  | cons b bs ih =>
    exact before (rows bs (filtered b) ∅ out _ (ih (emitBlock out b)))

theorem finish (xs : Words) (h : xs.length ≤ 2^34) :
    Returns (.start xs) (NativeVm.Model.prepare xs) := by
  apply before
  rw [tick, graph_ok, ite_eq_left rfl, header_eq xs h, ← P56.refinement xs]
  exact blocks (chunks xs) ((P55.iv xs).toList ++ [xs.length.toUInt64])

theorem unique (s : State) (x y : Words) (hx : Returns s x) (hy : Returns s y) : x = y := by
  obtain ⟨n, hn⟩ := hx
  obtain ⟨m, hm⟩ := hy
  have stay (k : Nat) (z : Words) : advance k (.done z) = .done z := by
    induction k with
    | zero => rfl
    | succ k ih => exact ih
  induction n generalizing m s with
  | zero =>
    change s = .done x at hn
    rw [hn, stay] at hm
    exact State.done.inj hm
  | succ n ih =>
    cases m with
    | zero =>
      change s = .done y at hm
      rw [hm, stay] at hn
      exact (State.done.inj hn).symm
    | succ m => exact ih (s := tick s) (m := m) hn hm

theorem execution (xs out : Words) (h : xs.length ≤ 2^34) :
    Returns (.start xs) out ↔ out = NativeVm.Model.prepare xs := by
  constructor
  · intro hs
    exact unique _ _ _ hs (finish xs h)
  · intro he
    rw [he]
    exact finish xs h

theorem certified :
    Caller.body = Expected.body ∧
    Printed.original = P56.listing false false false false ∧
    routes Caller.edges = true ∧
    ∀ xs out : Words, xs.length ≤ 2^34 →
      (Returns (.start xs) out ↔ out = NativeVm.Model.prepare xs) :=
  ⟨rfl, P56.original, graph_ok, execution⟩

#print axioms graph_ok
#print axioms exact_args
#print axioms header_eq
#print axioms grouping
#print axioms stable
#print axioms ties
#print axioms suffix_eq
#print axioms before
#print axioms entries
#print axioms rows
#print axioms blocks
#print axioms finish
#print axioms unique
#print axioms execution
#print axioms certified
end P57
