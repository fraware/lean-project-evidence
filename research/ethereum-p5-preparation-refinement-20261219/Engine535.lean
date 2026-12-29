import Resume534

namespace Engine535
open Mir534 Operational533 Owner533 Observation532 Sources531
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- One forced initialization per thread. The environment chooses a thread,
-- lag in the write history, spurious failure and callback outcome.
structure Choice where
  tid : Nat
  lag : Nat := 0
  spur : Bool := false
  poison : Bool := false

inductive Phase where
  | check | enter | claim (value : Nat) | enqueue | wake | finish | done
  deriving DecidableEq

def branch (v : Nat) : Phase :=
  match Dispatch534.execute v 5 1 0 with
  | some (.atomic 109 old _) => .claim old
  | some (.atomic 118 _ _) => .enqueue
  | some .wait => .wake
  | some .done => .done
  | _ => .done

def advanceThread (f : Frame) (v : Nat) : Phase :=
  match f.pc with
  | 800 => if v = 0 then .done else .enter
  | 100 | 122 => branch v
  | 109 => if f.won then .finish else branch v
  | 118 => if f.won then .wake else branch v
  | _ => .done

def localAt (q : Stream) : Nat → Nat → Phase
  | 0, _ => .check
  | i+1, t => if (q i).tid = t then advanceThread (q i) (observe (lower q) i).seen
    else localAt q i t

def emitFrame (q : Stream) (i : Nat) (c : Choice) : Option Frame :=
  let p := lower q
  let tip := (history p i).length
  let rank := max (view p i c.tid) (tip - c.lag)
  let current := ((history p i).getLast?.map (fun j => output (p j).kind)).getD 3
  let win := fun (old : Nat) => !c.spur && rank == tip && current == old
  match localAt q i c.tid with
  | .check => some ⟨800,c.tid,0,false,rank⟩
  | .enter => some ⟨100,c.tid,0,false,rank⟩
  | .claim v => some ⟨109,c.tid,v,win v,rank⟩
  | .enqueue => some ⟨118,c.tid,1,win 1,rank⟩
  | .wake => some ⟨122,c.tid,0,false,rank⟩
  | .finish => some ⟨200,c.tid,if c.poison then 2 else 0,false,tip⟩
  | .done => none

def blank : Frame := ⟨0,0,0,false,0⟩

def generate (c : Nat → Choice) : Nat → Stream
  | 0 => fun _ => blank
  | i+1 =>
    let q := generate c i
    let f := (emitFrame q i (c i)).getD blank
    fun j => if j = i then f else q j

deriving instance DecidableEq for Frame
local instance (v : Nat) (k : Kind) : Decidable (response v k) := by
  cases k <;> unfold response <;> infer_instance

-- Replay the projected frame sequence against each prefix. This also rejects
-- attempts to schedule a thread after it has returned.
def accept (q : Stream) (i : Nat) (c : Choice) : Bool :=
  let p := lower q
  decide (emitFrame q i c = some (q i)) && permits p i &&
    match decode (q i) with
    | none => false
    | some x => decide (response (observe p i).seen x.op)

def check (c : Nat → Choice) (n : Nat) : Bool :=
  let q := generate c n
  (List.range n).all fun i => accept q i (c i)

theorem interval {q : Stream} {i : Nat} {c : Choice}
    (made : emitFrame q i c = some (q i))
    (prior : ∀ t, view (lower q) i t ≤ (history (lower q) i).length) :
    let p := lower q
    view p i (p i).tid ≤ (p i).choice ∧ (p i).choice ≤ (history p i).length ∧
    (modifying p i = true → (p i).choice = (history p i).length) := by
  let p := lower q
  have bound := prior c.tid
  change view p i (q i).tid ≤ (q i).timestamp ∧
    (q i).timestamp ≤ (history p i).length ∧
    (changes (((decode (q i)).getD ⟨.load,0,0⟩).op) = true →
      (q i).timestamp = (history p i).length)
  generalize he : q i = f
  change emitFrame q i c = some (q i) at made
  rw [he] at made
  unfold emitFrame at made
  dsimp only at made
  split at made <;> cases made
  all_goals
    simp [decode,code,P525.fastBlock800,P525.fastBlock100,P525.fastBlock109,
      P525.fastBlock118,P525.fastBlock122,P525.fastBlock200,evalBlock,changes,p]
    <;> try omega
  all_goals
    try split
    all_goals simp_all [changes, Bool.and_eq_true] <;> grind

theorem simulate {c : Nat → Choice} {n : Nat} (ok : check c n = true) :
    Trace (generate c n) n := by
  let q := generate c n
  let p := lower q
  have passed (i : Nat) (hi : i < n) :
      emitFrame q i (c i) = some (q i) ∧ permits p i = true ∧
      ∃ x, decode (q i) = some x ∧ response (observe p i).seen x.op := by
    have a : accept q i (c i) = true := List.all_eq_true.mp ok i (List.mem_range.mpr hi)
    unfold accept at a
    simp only [Bool.and_eq_true,decide_eq_true_eq] at a
    refine ⟨a.1.1,a.1.2,?_⟩
    have b := a.2
    split at b
    · contradiction
    · rename_i x eq
      exact ⟨x,eq,of_decide_eq_true b⟩
  have prior (j : Nat) (hj : j ≤ n) : ∀ t, view p j t ≤ (history p j).length := by
    induction j with
    | zero => intro t; simp [view]
    | succ j ih =>
      intro t
      have prev := ih (by omega)
      have good := interval (passed j (by omega)).1 prev
      have ext : history p (j+1) = history p j ++ [j].filter (modifying p) := by
        rw [history,List.range_succ,List.filter_append]; rfl
      rw [view.eq_2,ext,List.length_append]
      split
      · have lim : (p j).choice ≤ (history p j).length := good.2.1
        cases e : modifying p j <;> simp [after,e,lim]
      · exact Nat.le_trans (prev t) (Nat.le_add_right _ _)
  intro i hi
  obtain ⟨made,own,resp⟩ := passed i hi
  obtain ⟨lo,up,last⟩ := interval made (prior i (Nat.le_of_lt hi))
  exact ⟨resp,lo,up,last,own⟩

theorem lawful {c : Nat → Choice} {n : Nat} (ok : check c n = true) :
    legal (lower (generate c n)) n = true := simulation (simulate ok)

def demo (i : Nat) : Choice :=
  match i with
  | 0 | 1 | 3 => {tid := 1}
  | 2 => {tid := 1, spur := true}
  | 4 | 5 | 6 | 8 | 9 | 10 => {tid := 2}
  | 7 => {tid := 1, poison := true}
  | _ => {tid := 3}

-- Claim after spurious failure, enqueue, poison, wake, retry, publish, read.
theorem controls :
    check demo 12 = true ∧ check demo 13 = false ∧
    src (lower (generate demo 12)) 11 = some 10 ∧
    (generate demo 12 2).won = false ∧ (generate demo 12 9).live = 2 := by decide +kernel

#print axioms interval
#print axioms simulate
#print axioms lawful
#print axioms controls
end Engine535
