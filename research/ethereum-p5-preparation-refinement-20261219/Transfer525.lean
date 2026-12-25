import Bound525

namespace P525
open P524 P523 P520
set_option maxRecDepth 16384
set_option maxHeartbeats 32000000

def source (d : Bool) : Code := if d then debugSource else fastSource

theorem translation (d : Bool) : source d = program d := by
  cases d
  · exact fastExact
  · exact debugExact

-- Equality includes the rejection default and arbitrary initial states.
theorem execution (d : Bool) (env : Contracts) (i : Input) (fuel pc : Nat)
    (s : State) (bank : Bank) :
    (exec (source d) env i fuel (source d pc) s).eval bank =
    (exec (program d) env i fuel (program d pc) s).eval bank := by
  rw [translation]

-- Run the denotation of a byte-certified basic block at its checked PC.
-- All subsequent fetches use the source table on the left.
theorem blockExecution {d : Bool} {pc : Nat} {cleanup : Bool} {lines : List Line}
    {raw : List Nat} (h : Certified (program d) pc cleanup lines raw)
    (env : Contracts) (i : Input) (fuel : Nat) (s : State) (bank : Bank) :
    blockBytes pc cleanup lines = raw ∧
    (exec (source d) env i fuel (denote pc lines) s).eval bank =
    (exec (program d) env i fuel (program d pc) s).eval bank := by
  refine ⟨h.1, ?_⟩
  rw [translation, h.2]

def startAt (d : Bool) (a b c : Nat) :=
  exec (source d) {} {a := a, b := b, c := c} 128 (source d 0) {rows := [mark 6]}

def turnAt (d : Bool) (y m p : Nat) (won : Bool) :=
  exec (source d) {} {reply := y, mode := m, prior := p, won := won}
    128 (source d 101) headerState

theorem entryPreserved {d : Bool} {a b c : Nat} (ha : a ∈ words) (hb : b ∈ words)
    (hc : c ∈ words) (bank : Bank) :
    (startAt d a b c).eval bank = some (entry d a b c) := by
  unfold startAt
  rw [translation]
  exact startFull ha hb hc bank

theorem turnPreserved {d : Bool} {x y m p : Nat} {rs : List Row} {bank : Bank}
    (h : Reach d x rs) (hx : x ∈ words) (hy : y ∈ words)
    (hm : m ∈ [0,1,2]) (hp : p ∈ [1,5]) (won : Bool) (ext : Ext (header x) bank) :
    ∃ s, (turnAt d y m p won).eval bank = some s ∧ iteration d x y m p won = some s ∧
      Reach d s.dest (s.rows.reverse ++ rs) ∧ exitOK s = true := by
  unfold turnAt
  rw [translation]
  exact turnFull h hx hy hm hp won ext

#print axioms translation
#print axioms execution
#print axioms blockExecution
#print axioms entryPreserved
#print axioms turnPreserved
end P525
