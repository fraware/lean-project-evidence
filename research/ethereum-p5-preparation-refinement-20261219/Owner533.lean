import Operational533
namespace Owner533
open Operational533 Sources531 Observation532
set_option maxHeartbeats 3000000
set_option maxRecDepth 8192

-- The running owner is the successful claim occurrence, not the queue update.
def owner (p : Schedule) : Nat → Option Nat
  | 0 => none
  | i+1 => match classify (p i).kind with
    | .claim => some i
    | .unwind | .publish => none
    | _ => owner p i

def permits (p : Schedule) (i : Nat) : Bool :=
  match classify (p i).kind with
  | .claim => (owner p i).isNone
  | .unwind | .publish =>
    match owner p i with
    | none => false
    | some j => (p j).tid == (p i).tid
  | _ => true

def legal (p : Schedule) (n : Nat) := run p n && (List.range n).all (permits p)

theorem origin (p : Schedule) (n j : Nat) (h : owner p n = some j) :
    j < n ∧ classify (p j).kind = .claim := by
  induction n with
  | zero => contradiction
  | succ n ih =>
    cases e : classify (p n).kind <;> simp [owner,e] at h
    all_goals first
      | exact ⟨Nat.lt_succ_of_lt (ih h).1,(ih h).2⟩
      | subst j; exact ⟨Nat.lt_succ_self _,e⟩

theorem sameThread {p : Schedule} {n i : Nat} (ok : legal p n = true) (lt : i < n)
    (ends : classify (p i).kind = .unwind ∨ classify (p i).kind = .publish) :
    ∃ j < i, owner p i = some j ∧ (p j).tid = (p i).tid ∧ classify (p j).kind = .claim := by
  have good := List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 i (List.mem_range.mpr lt)
  cases eq : owner p i with
  | none => rcases ends with e | e <;> simp [permits,e,eq] at good
  | some j =>
    have prev := origin p i j eq
    refine ⟨j,prev.1,rfl,?_,prev.2⟩
    rcases ends with e | e <;> simpa [permits,e,eq] using good

def schedule (xs : List Request) : Schedule := fun i => xs.getD i ⟨0,.load,0⟩

-- Use fresh merges, enumerate timestamp choices and discard inconsistent
-- values immediately. No P5.30 decoder is used by this search.
def extendLogs (xs : List Request) : List Obs → List (List Request)
  | [] => [xs]
  | o::os => (List.range ((history (schedule xs) xs.length).length + 1)).flatMap fun c =>
    let ys := xs ++ [⟨o.tid,o.kind,c⟩]
    let p := schedule ys
    if legal p ys.length && decide (observe p xs.length = o) then extendLogs ys os else []

def candidates (l r : List Obs) :=
  (shuffles (l.length+r.length) l r).flatMap (extendLogs [])

def signature (xs : List Request) := (List.range xs.length).map fun i =>
  let p := schedule xs
  ((p i).tid,match (p i).kind with
    | .swap _ => 0
    | _ => ((src p i).map Nat.succ).getD 0)

def legacy (xs : List Machine530.Input) := xs.map fun x =>
  (x.2.1,match x.2.2 with
    | .load n | .cas _ _ _ n => n
    | .swap _ => 0)

def switched (i : Nat) : Request :=
  if i = 0 then ⟨1,.cas 3 1 true,0⟩ else ⟨2,.swap 0,1⟩

theorem rejects : run switched 2 = true ∧ legal switched 2 = false ∧ legal trial 7 = true :=
  by decide +kernel

#print axioms origin
#print axioms sameThread
#print axioms rejects
end Owner533
