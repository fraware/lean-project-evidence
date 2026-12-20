import Program58
import PrepareCFG

namespace P58
open P56 (Words)

-- P57 states correspond to the entry, three iterator heads and terminal states.
def liftState : P57.State → Machine
  | .start xs => .live 0 (.input xs)
  | .blocks bs out => .live 6 (.blocks bs out)
  | .rows bs ps m out => .live 16 (.rows bs ps m out)
  | .entries bs es out => .live 29 (.entries bs es out)
  | .done out => .halted out
  | .fault => .stuck

def span : P57.State → Nat
  | .start _ => 6
  | .blocks [] _ => 3
  | .blocks (_ :: _) _ => 8
  | .rows _ [] _ _ => 10
  | .rows _ (_ :: _) _ _ => 6
  | .entries _ [] _ => 4
  | .entries _ (_ :: _) _ => 9
  | .done _ | .fault => 1

abbrev drive := run code Caller.edges

set_option maxRecDepth 4096 in
set_option maxHeartbeats 1500000 in
theorem segment (s : P57.State) :
    drive (span s) (liftState s) = liftState (P57.tick s) := by
  cases s with
  | start xs => rw [P57.tick, P57.graph_ok, ite_eq_left rfl]; rfl
  | blocks bs out => cases bs <;> rfl
  | rows bs ps m out => cases ps <;> rfl
  | entries bs es out => cases es <;> rfl
  | done out => rfl
  | fault => rfl

theorem span_bounds (s : P57.State) : 1 ≤ span s ∧ span s ≤ 10 := by
  cases s with
  | blocks bs out => cases bs <;> simp [span]
  | rows bs ps m out => cases ps <;> simp [span]
  | entries bs es out => cases es <;> simp [span]
  | _ => simp [span]

theorem run_add (a b : Nat) (m : Machine) :
    drive (a + b) m = drive b (drive a m) := by
  induction a generalizing m with
  | zero => rw [Nat.zero_add]; rfl
  | succ a ih =>
    rw [Nat.succ_add]
    exact ih (step code Caller.edges m)

def cost : Nat → P57.State → Nat
  | 0, _ => 0
  | k+1, s => span s + cost k (P57.tick s)

theorem simulation (k : Nat) (s : P57.State) :
    drive (cost k s) (liftState s) = liftState (P57.advance k s) := by
  induction k generalizing s with
  | zero => rfl
  | succ k ih =>
    rw [cost, run_add, segment]
    exact ih (P57.tick s)

theorem cost_bounds (k : Nat) (s : P57.State) : k ≤ cost k s ∧ cost k s ≤ 10*k := by
  induction k generalizing s with
  | zero => simp [cost]
  | succ k ih =>
    have h := ih (P57.tick s)
    have b := span_bounds s
    rw [cost]
    omega

def Returns (xs out : Words) := ∃ n, drive n (.live 0 (.input xs)) = .halted out

theorem finish (xs : Words) (h : xs.length ≤ 2^34) :
    Returns xs (NativeVm.Model.prepare xs) := by
  obtain ⟨k, hk⟩ := P57.finish xs h
  have hs := simulation k (.start xs)
  rw [hk] at hs
  exact ⟨cost k (.start xs), hs⟩

theorem unique (xs x y : Words) (hx : Returns xs x) (hy : Returns xs y) : x = y := by
  obtain ⟨n, hn⟩ := hx
  obtain ⟨m, hm⟩ := hy
  have stay (k : Nat) (z : Words) : drive k (.halted z) = .halted z := by
    induction k with
    | zero => rfl
    | succ k ih => exact ih
  have eq := congrArg (fun k => drive k (.live 0 (.input xs))) (Nat.add_comm n m)
  change drive (n+m) _ = drive (m+n) _ at eq
  rw [run_add, run_add m n, hn, hm, stay, stay] at eq
  exact Machine.halted.inj eq

theorem execution (xs out : Words) (h : xs.length ≤ 2^34) :
    Returns xs out ↔ out = NativeVm.Model.prepare xs := by
  constructor
  · intro hx
    exact unique _ _ _ hx (finish xs h)
  · intro eq
    rw [eq]
    exact finish xs h

theorem transfer (xs out : Words) (h : xs.length ≤ 2^34) :
    Returns xs out ↔ P57.Returns (.start xs) out :=
  (execution xs out h).trans (P57.execution xs out h).symm

-- Retain an arbitrary pending row iterator while redirecting its back edge.
def redirect (pc : Nat) := if pc = 48 then [6] else Caller.edges pc

theorem wrong_edge (bs : Blocks) (ps : Rows) (m : P51.Groups) (out : Words) :
    run code redirect 2 (.live 48 (.rows bs ps m out)) = .stuck := by rfl

theorem good_edge (bs : Blocks) (ps : Rows) (m : P51.Groups) (out : Words) :
    drive 2 (.live 48 (.rows bs ps m out)) = .live 17 (.rows bs ps m out) := by rfl

#print axioms segment
#print axioms span_bounds
#print axioms run_add
#print axioms simulation
#print axioms cost_bounds
#print axioms finish
#print axioms unique
#print axioms execution
#print axioms transfer
#print axioms wrong_edge
#print axioms good_edge
end P58
