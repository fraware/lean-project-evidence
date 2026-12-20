import TypedMir

/- Successful block semantics for the pinned prepare fragment.
   The machine takes its own code and successor table. No P57 import.
   Library calls are atomic, immutable borrows are values, and identity
   transfers erase moves, drops, iterator wrappers and bookkeeping. -/
namespace P58
open P56 (Words W)
open P52 (Entry)

inductive Op where
  | hash
  | copyIV
  | pushLength
  | chunkBlocks
  | intoBlocks
  | initBlocks
  | nextBlock
  | caseBlock
  | impossible
  | newMap
  | ret
  | iterBlock
  | enumerate
  | filterRows
  | intoRows
  | initRows
  | nextRow
  | caseRow
  | lookup
  | intoMap
  | getDefault
  | pushPosition
  | collect
  | borrowSort
  | sortKey
  | countMembers
  | pushCount
  | intoEntries
  | initEntries
  | nextEntry
  | caseEntry
  | countPositions
  | dropIter
  | extendPair
  | borrowPositions
  | chunkPositions
  | mapPack
  | extendWords
  | dropPositions
  | endBlock
  | repeatRows

abbrev Blocks := List Words
abbrev Rows := List P51.Row
abbrev Members := List Entry

-- Only values live across a block boundary are retained.
inductive Frame where
  | input (xs : Words)
  | digest (xs iv : Words)
  | header (xs out : Words)
  | blocks (bs : Blocks) (out : Words)
  | block (bs : Blocks) (b : Words) (m : P51.Groups) (out : Words)
  | rows (bs : Blocks) (ps : Rows) (m : P51.Groups) (out : Words)
  | slot (bs : Blocks) (ps : Rows) (m : P51.Groups) (p : P51.Row) (out : Words)
  | bucket (bs : Blocks) (ps : Rows) (m : P51.Groups) (p : P51.Row) (old out : Words)
  | entries (bs : Blocks) (es : Members) (out : Words)
  | counted (bs : Blocks) (es : Members) (n : Nat) (out : Words)
  | pair (bs : Blocks) (es : Members) (e : Entry) (n : Nat) (out : Words)
  | positions (bs : Blocks) (es : Members) (ps out : Words)
  | chunks (bs : Blocks) (es : Members) (parts : Blocks) (out : Words)
  | packed (bs : Blocks) (es : Members) (ws out : Words)

inductive Machine where
  | live (pc : Nat) (frame : Frame)
  | halted (out : Words)
  | stuck

abbrev Edges := Nat → List Nat

def iv (xs : Words) : Words :=
  let n := xs.length
  let count := (n + 2) % 2^64
  let bytes := (9 + (8 * n) % 2^64) % 2^64
  let word := fun i => if i < count then P56.eval P56.unusedFold P56.callback (⟨xs⟩, i) else 0
  let state := P54.sponge word bytes
  (Vector.ofFn fun i : Fin 4 => LeanVM.Semantics.Keccak.lane state i).toList

def keep (p : P51.Row) :=
  P56.eval P56.unusedFold (P56.predicate false) ⟨(p.2, ⟨p.1⟩)⟩

def freq (e : Entry) := P56.eval P56.unusedFold P56.key ⟨e⟩

def jump (targets : List Nat) (arm : Nat) (f : Frame) : Machine :=
  match targets[arm]? with
  | some pc => .live pc f
  | none => .stuck

-- Successor slots 0 and 1 encode None and Some at the iterator switches.
-- The live iterator is represented by its unconsumed suffix until elimination.
def execute (targets : List Nat) (op : Op) (f : Frame) : Machine :=
  let go := jump targets 0
  match op, f with
  | .hash, .input xs => go (.digest xs (iv xs))
  | .copyIV, .digest xs ws => go (.header xs ws)
  | .pushLength, .header xs out => go (.header xs (out ++ [xs.length.toUInt64]))
  | .chunkBlocks, .header xs out => go (.blocks (P53.slices 8191 xs) out)
  | .intoBlocks, .blocks .. | .initBlocks, .blocks .. | .nextBlock, .blocks .. => go f
  | .caseBlock, .blocks bs _ => jump targets (if bs.isEmpty then 0 else 1) f
  | .ret, .blocks [] out => .halted out
  | .newMap, .blocks (b :: bs) out => go (.block bs b ∅ out)
  | .iterBlock, .block .. => go f
  | .enumerate, .block bs b m out => go (.rows bs b.zipIdx m out)
  | .filterRows, .rows bs ps m out => go (.rows bs (ps.filter keep) m out)
  | .intoRows, .rows .. | .initRows, .rows .. | .nextRow, .rows .. => go f
  | .caseRow, .rows _ ps _ _ => jump targets (if ps.isEmpty then 0 else 1) f
  | .lookup, .rows bs (p :: ps) m out => go (.slot bs ps m p out)
  | .getDefault, .slot bs ps m p out => go (.bucket bs ps m p (m.getD p.1 []) out)
  | .pushPosition, .bucket bs ps m p old out =>
    go (.rows bs ps (m.insert p.1 (old ++ [p.2.toUInt64])) out)
  | .repeatRows, .rows .. => go f
  | .intoMap, .rows bs [] m out => go (.entries bs m.toList out)
  | .collect, .entries .. | .borrowSort, .entries .. => go f
  | .sortKey, .entries bs es out =>
    go (.entries bs (es.mergeSort (fun a b => decide (freq a ≤ freq b))) out)
  | .countMembers, .entries bs es out => go (.counted bs es es.length out)
  | .pushCount, .counted bs es n out => go (.entries bs es (out ++ [n.toUInt64]))
  | .intoEntries, .entries .. | .initEntries, .entries .. | .nextEntry, .entries .. => go f
  | .caseEntry, .entries _ es _ => jump targets (if es.isEmpty then 0 else 1) f
  | .countPositions, .entries bs (e :: es) out => go (.pair bs es e e.2.length out)
  | .extendPair, .pair bs es e n out => go (.positions bs es e.2 (out ++ [e.1, n.toUInt64]))
  | .borrowPositions, .positions .. => go f
  | .chunkPositions, .positions bs es ps out => go (.chunks bs es (P53.slices 3 ps) out)
  | .mapPack, .chunks bs es parts out => go (.packed bs es (parts.map P56.pack) out)
  | .extendWords, .packed bs es ws out => go (.entries bs es (out ++ ws))
  | .dropPositions, .entries .. | .dropIter, .entries _ [] _ => go f
  | .endBlock, .entries bs [] out => go (.blocks bs out)
  | _, _ => .stuck

def step (code : Nat → Op) (edges : Edges) : Machine → Machine
  | .live pc f => execute (edges pc) (code pc) f
  | .halted out => .halted out
  | .stuck => .stuck

def run (code : Nat → Op) (edges : Edges) : Nat → Machine → Machine
  | 0, m => m
  | n+1, m => run code edges n (step code edges m)

end P58
