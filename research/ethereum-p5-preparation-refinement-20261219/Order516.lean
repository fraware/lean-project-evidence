import Atomic515
namespace P516
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515

-- A finite modification order of the single shared Once word. The
-- second index tracks which initializer holds the completion guard.
-- Nonmodifying operations do not participate in this order.
structure Rmw where
  tid : Nat
  old : Nat
  new : Nat
  deriving DecidableEq

inductive Chain : List Rmw → Nat → Option Nat → Prop where
  | start : Chain [] 3 none
  | win {xs x} (t : Nat) (prev : Chain xs x none) (eligible : x = 3 ∨ x = 2) :
      Chain (xs ++ [⟨t,x,1⟩]) 1 (some t)
  | queue {xs t} (u : Nat) (prev : Chain xs 1 (some t)) (other : t ≠ u) :
      Chain (xs ++ [⟨u,1,5⟩]) 5 (some t)
  | finish {xs x t} (y : Nat) (prev : Chain xs x (some t))
      (busy : x = 1 ∨ x = 5) (result : y = 2 ∨ y = 0) :
      Chain (xs ++ [⟨t,x,y⟩]) y none

-- Only this transition writes zero. Selecting an arbitrary reads-from
-- source returning COMPLETE therefore selects the final modification.
theorem unique_source {xs x t} (h : Chain xs x t) :
    (x = 0 ∧ t = none ∧ ∃ w, xs.getLast? = some w ∧ xs.filter (fun a => a.new == 0) = [w]) ∨
    (x ≠ 0 ∧ xs.filter (fun a => a.new == 0) = []) := by
  induction h with
  | start => exact .inr ⟨by decide,rfl⟩
  | win t _ eligible ih =>
    rcases ih with ⟨hz,_⟩ | ⟨_,empty⟩
    · omega
    · right
      exact ⟨by decide, by simp [List.filter_append,empty]⟩
  | queue u _ _ ih =>
    rcases ih with ⟨hz,_⟩ | ⟨_,empty⟩
    · contradiction
    · exact .inr ⟨by decide, by simp [List.filter_append,empty]⟩
  | finish y _ busy result ih =>
    rcases ih with ⟨hz,_⟩ | ⟨_,empty⟩
    · omega
    · rcases result with rfl | rfl
      · exact .inr ⟨by decide, by simp [List.filter_append,empty]⟩
      · left
        simp [List.filter_append,empty]

-- Normalize private work immediately before the successful swap.
-- No observer is allowed to see the private allocation before release.
def encode (a : Rmw) : List (List Nat) :=
  if a.new = 1 then [[a.tid,1,a.old,1,quoted512.getD 7 0,quoted512.getD 8 0]]
  else if a.new = 5 then [[a.tid,1,1,5,quoted512.getD 9 0,quoted512.getD 10 0]]
  else
    let sw := [a.tid,2,a.old,a.new,quoted512.getD 11 0,0]
    if a.new = 0 then [[a.tid,3,a.old,a.old,0,0],[a.tid,4,a.old,a.old,0,0],sw] else [sw]

def state (b : Buffer) (x : Nat) (owner : Option Nat) : Local :=
  match owner with
  | some t => .running t (x == 5)
  | none => if x = 0 then .complete b else .free (x == 2)

variable {M : Type} {g : Guest} {ops : Ops M} {b : Buffer}
  (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)

theorem append_run {s z : Local} {xs : List (List Nat)}
    (ok : replayOps hl hw s xs = some z) (ys : List (List Nat)) :
    replayOps hl hw s (xs ++ ys) = replayOps hl hw z ys := by
  induction xs generalizing s with
  | nil =>
    simp [replayOps] at ok
    rw [ok, List.nil_append]
  | cons op rest ih =>
    cases h : decodeOp hl hw s op with
    | none => simp [replayOps, h] at ok
    | some r =>
      simp only [replayOps,h] at ok
      simp only [List.cons_append,replayOps,h]
      exact ih ok

set_option maxHeartbeats 1000000 in
theorem normalize {xs x t} (h : Chain xs x t) :
    replayOps hl hw (.free false) (xs.flatMap encode) = some (state b x t) := by
  induction h with
  | start => rfl
  | win t _ eligible ih =>
    rw [List.flatMap_append, append_run hl hw ih]
    rcases eligible with rfl | rfl <;> rfl
  | queue u _ other ih =>
    rw [List.flatMap_append, append_run hl hw ih]
    simp [state,encode,quoted512,replayOps,decodeOp,other]
  | finish y _ busy result ih =>
    rw [List.flatMap_append, append_run hl hw ih]
    rcases busy with rfl | rfl <;> rcases result with rfl | rfl <;>
      simp [state,encode,quoted512,replayOps,decodeOp,word]

def acq (tid : Nat) : List Nat := [tid,6,0,0,quoted512.getD 12 0,0]

theorem loads (ts : List Nat) :
    replayOps hl hw (.complete b) (ts.map acq) = some (.complete b) := by
  induction ts with
  | nil => rfl
  | cons t ts ih => exact ih

theorem project {xs x t} (h : Chain xs x t)
    {w : Rmw} (rf : w ∈ xs) (seen : w.new = 0) (ts : List Nat) :
    xs.getLast? = some w ∧
    replayOps hl hw (.free false) (xs.flatMap encode ++ ts.map acq) = some (.complete b) := by
  have hw' : w ∈ xs.filter (fun a => a.new == 0) := List.mem_filter.mpr ⟨rf,by simp [seen]⟩
  rcases unique_source h with ⟨rfl,rfl,v,last,one⟩ | ⟨_,empty⟩
  · rw [one,List.mem_singleton] at hw'
    subst v
    exact ⟨last,(append_run hl hw (normalize hl hw h) _).trans (loads hl hw ts)⟩
  · rw [empty] at hw'
    contradiction

#print axioms unique_source
#print axioms append_run
#print axioms normalize
#print axioms loads
#print axioms project
end P516
