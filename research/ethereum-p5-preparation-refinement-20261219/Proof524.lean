import Program524
namespace P524
open P520 P523
set_option maxRecDepth 32768
set_option maxHeartbeats 64000000

def emptyBank : Bank := fun _ => none

def start (d : Bool) (a b c : Nat) :=
  exec (program d) {} {a := a, b := b, c := c} 128 (program d 0) {rows := [mark 6]}

def turn (d : Bool) (y m p : Nat) (won : Bool) :=
  exec (program d) {} {reply := y, mode := m, prior := p, won := won}
    128 (program d 101) headerState

def starts (d : Bool) :=
  words.all fun a => words.all fun b => words.all fun c =>
    decide ((start d a b c).eval emptyBank = some (entry d a b c))

def turns (d : Bool) :=
  words.all fun x => words.all fun y => [0,1,2].all fun m =>
    [1,5].all fun p => [true,false].all fun won =>
      decide ((turn d y m p won).eval (header x) = iteration d x y m p won)

#eval [starts false,starts true,turns false,turns true]
theorem startCheck (d : Bool) : starts d = true := by cases d <;> decide +kernel
theorem turnCheck (d : Bool) : turns d = true := by cases d <;> decide +kernel

theorem startFull {d : Bool} {a b c : Nat} (ha : a ∈ words) (hb : b ∈ words)
    (hc : c ∈ words) (bank : Bank) :
    (start d a b c).eval bank = some (entry d a b c) := by
  have ab := List.all_eq_true.mp (startCheck d) a ha
  have bc := List.all_eq_true.mp ab b hb
  apply (start d a b c).stable (x := emptyBank)
  · intro j v h
    cases h
  · exact of_decide_eq_true (List.all_eq_true.mp bc c hc)

theorem sparseTurn {d : Bool} {x y m p : Nat} (hx : x ∈ words) (hy : y ∈ words)
    (hm : m ∈ [0,1,2]) (hp : p ∈ [1,5]) (won : Bool) :
    (turn d y m p won).eval (header x) = iteration d x y m p won := by
  have a := List.all_eq_true.mp (turnCheck d) x hx
  have b := List.all_eq_true.mp a y hy
  have c := List.all_eq_true.mp b m hm
  have e := List.all_eq_true.mp c p hp
  have hw : won ∈ [true,false] := by cases won <;> simp
  exact of_decide_eq_true (List.all_eq_true.mp e won hw)

theorem turnFull {d : Bool} {x y m p : Nat} {rs : List Row} {bank : Bank}
    (h : Reach d x rs) (hx : x ∈ words) (hy : y ∈ words)
    (hm : m ∈ [0,1,2]) (hp : p ∈ [1,5]) (won : Bool) (ext : Ext (header x) bank) :
    ∃ s, (turn d y m p won).eval bank = some s ∧ iteration d x y m p won = some s ∧
      Reach d s.dest (s.rows.reverse ++ rs) ∧ exitOK s = true := by
  obtain ⟨s,e,r,t⟩ := iterateLoop h hx hy hm hp won
  exact ⟨s,(turn d y m p won).stable ext ((sparseTurn hx hy hm hp won).trans e),e,r,t⟩

theorem irrelevant {d : Bool} {x y m p : Nat} {rs : List Row} {u v : Bank}
    (h : Reach d x rs) (hx : x ∈ words) (hy : y ∈ words)
    (hm : m ∈ [0,1,2]) (hp : p ∈ [1,5]) (won : Bool)
    (hu : Ext (header x) u) (hv : Ext (header x) v) :
    (turn d y m p won).eval u = (turn d y m p won).eval v := by
  obtain ⟨s,e,k,_⟩ := turnFull h hx hy hm hp won hu
  exact e.trans ((turn d y m p won).stable hv ((sparseTurn hx hy hm hp won).trans k)).symm

-- Transition premises only mention the interpreter and input domains.
inductive History (d : Bool) : Nat → List Row → Prop where
  | initial : History d 6 []
  | enter {rs a b c bank s} : History d 6 rs → a ∈ words → b ∈ words → c ∈ words →
      (start d a b c).eval bank = some s → History d s.dest (s.rows.reverse ++ rs)
  | loop {rs x y m p won bank s} : History d x rs → x ∈ words → y ∈ words →
      m ∈ [0,1,2] → p ∈ [1,5] → Ext (header x) bank →
      (turn d y m p won).eval bank = some s → History d s.dest (s.rows.reverse ++ rs)
  | retry {rs} : History d 11 rs → History d 6 rs
  | caught {rs} : History d 12 rs → History d 6 rs
  | probe {rs} : History d 6 rs → History d 6 (readWord 2 :: rs)

theorem refine {d : Bool} {x : Nat} {rs : List Row} (h : History d x rs) :
    Reach d x rs := by
  induction h with
  | initial => exact .initial
  | enter _ ha hb hc e ih =>
    rw [startFull ha hb hc] at e
    cases e
    exact enterLoop ih ha hb hc
  | @loop rs x y m p won bank s _ hx hy hm hp ext e ih =>
    obtain ⟨t,run',_,r,_⟩ := turnFull ih hx hy hm hp won ext
    rw [run'] at e
    cases e
    exact r
  | retry _ ih => exact .retry ih
  | caught _ ih => exact .caught ih
  | probe _ ih => exact .probe ih

theorem forward {d : Bool} {x : Nat} {rs : List Row} (h : History d x rs) :
    P522.Steps d rs (P523.pc x) := simulation (refine h)

def exampleRun (d : Bool) (m : Nat) (env : Contracts := {}) (st : State := headerState)
    (b : Bank := header 3) :=
  (exec (program d) env {mode := m, won := true} 128 (program d 101) st).eval b

theorem distinct (d : Bool) :
    ((exampleRun d 0).map Segment.dest, (exampleRun d 1).map Segment.dest,
      (exampleRun d 2).map Segment.dest) = (some 10,some 11,some 12) := by
  cases d <;> decide +kernel

theorem controls (d : Bool) :
    exampleRun d 0 {slotLive := false} = none ∧
    exampleRun d 0 {callbackLive := false} = none ∧
    exampleRun d 0 {wordLive := false} = none ∧
    exampleRun d 0 {} headerState (fun i => if i == 405 then some 0 else header 3 i) = none ∧
    (turn d 2 0 1 false).eval emptyBank = none ∧
    (exec (program d) {} {} 128 (program d 101)
      {headerState with stack := []}).eval (header 3) = none := by
  cases d <;> decide +kernel

#print axioms startCheck
#print axioms turnCheck
#print axioms startFull
#print axioms sparseTurn
#print axioms turnFull
#print axioms irrelevant
#print axioms refine
#print axioms forward
#print axioms distinct
#print axioms controls
end P524
