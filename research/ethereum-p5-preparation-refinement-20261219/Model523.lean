import Mini
namespace P523
open P520 P522

-- 0,1,2,3,5 are loop-header words. 6 is entry. Distinct exits:
-- 7 get hit, 8 force hit, 9 loop completion, 10 published,
-- 11 returned error and 12 unwind. Rows here are chronological.
structure Segment where
  dest : Nat
  rows : List Row
  deriving DecidableEq

structure Edge where
  origin : Nat
  body : Segment
  deriving DecidableEq

def row (op seen expected dst ord fail : Nat) : Row :=
  ⟨op,1,0,seen,expected,dst,if op == 2 || op == 3 || op == 7 then 1 else 0,ord,fail⟩

def words : List Nat := [0,1,2,3,5]

def mark (op : Nat) := row op 0 0 0 0 0
def readWord (v : Nat) := row 0 v 0 0 1 0

def post (d : Bool) : List Row :=
  if d then [readWord 0,mark 5] else [mark 5]

-- Outer wrapper summary, checked against the executed wrapper at every cut.
def entry (d : Bool) (a b c : Nat) : Segment :=
  if a == 0 then ⟨7,[mark 6,readWord a] ++ post d⟩
  else if b == 0 then ⟨8,[mark 6,readWord a,readWord b] ++ post d⟩
  else ⟨c,[mark 6,readWord a,readWord b,readWord c]⟩

def pc (s : Nat) : PC := if s < 6 then resumeAt s else .idle

def advance (d : Bool) : PC → List Row → Option PC
  | q, [] => some q
  | q, r :: rs => do
    if wellFormed r then
      let q' ← next d q r
      advance d q' rs
    else none

def exitOK (s : Segment) : Bool :=
  let ops := s.rows.map Row.op
  if s.dest < 6 then words.contains s.dest && !ops.contains 5
  else if s.dest == 11 then ops.contains 3 && !ops.contains 7 && !ops.contains 5
  else if s.dest == 12 then ops.contains 7 && !ops.contains 3 && !ops.contains 5
  else if s.dest == 7 then ops.getLast? == some 5 && ops.head? == some 6 &&
    (s.rows[1]?.map Row.seen == some 0)
  else if s.dest == 8 then ops.getLast? == some 5 && ops.head? == some 6 &&
    (s.rows[1]?.map Row.seen != some 0) && (s.rows[2]?.map Row.seen == some 0)
  else (s.dest == 9 || s.dest == 10) && ops.getLast? == some 5 &&
    !ops.contains 6 && (ops.contains 4 == (s.dest == 10))

def good (d : Bool) (e : Edge) : Bool :=
  !e.body.rows.isEmpty && exitOK e.body &&
  advance d (pc e.origin) e.body.rows == some (pc e.body.dest)

end P523
