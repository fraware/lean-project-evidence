import Caller518
namespace P518
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517

-- Separate language-level coherence from program-local control.
-- Lists are newest first. Other threads' modifications are invisible to local control.
def thread (u : Nat) (xs : List Rmw) := xs.filter fun a => a.tid == u

def predecessor : List Rmw → Prop
  | [] => True
  | a :: xs => predecessor xs ∧ a.old = current xs

-- None is an illegal control path. Some true is an outstanding guard.
-- Queued poison and queued incomplete are deliberately allowed at the CAS.
def runThread : List Rmw → Option Bool
  | [] => some false
  | a :: xs => do
    let guarded ← runThread xs
    if guarded then
      if a.new = 0 ∨ a.new = 2 then some false else none
    else if (a.old = 3 ∨ a.old = 2) ∧ a.new = 1 then some true
    else if (a.old = 7 ∨ a.old = 6) ∧ a.new = 5 then some true
    else if a.old = 1 ∧ a.new = 5 then some false
    else none

def LocalOK (xs : List Rmw) := ∀ u, runThread (thread u xs) ≠ none

theorem suffix {a : Rmw} {xs : List Rmw} (h : LocalOK (a :: xs)) : LocalOK xs := by
  intro u bad
  apply h u
  by_cases e : a.tid = u
  · have eq : thread u (a :: xs) = a :: thread u xs := by simp [thread,e]
    rw [eq,runThread,bad]
    rfl
  · simpa [thread,e] using bad

theorem reachable {xs : List Rmw} (h : valid xs) :
    current xs = 3 ∨ current xs = 2 ∨ current xs = 1 ∨ current xs = 5 ∨ current xs = 0 := by
  cases xs with
  | nil => exact .inl rfl
  | cons a xs =>
    change valid xs ∧ admissible a xs at h
    unfold admissible at h
    change a.new = 3 ∨ a.new = 2 ∨ a.new = 1 ∨ a.new = 5 ∨ a.new = 0
    omega

theorem projectMO {xs : List Rmw} (ord : predecessor xs) (ctrl : LocalOK xs) :
    valid xs ∧ ∀ u, runThread (thread u xs) = some (pending u xs) := by
  induction xs with
  | nil => exact ⟨trivial,by simp [thread,runThread,pending]⟩
  | cons a xs ih =>
    change predecessor xs ∧ a.old = current xs at ord
    obtain ⟨v,prev⟩ := ih ord.1 (suffix ctrl)
    have range := reachable v
    have old := ord.2
    have same : thread a.tid (a :: xs) = a :: thread a.tid xs := by simp [thread]
    have ok := ctrl a.tid
    rw [same,runThread,prev] at ok
    have step : admissible a xs ∧
        runThread (thread a.tid (a :: xs)) = some (pending a.tid (a :: xs)) := by
      rw [same,runThread,prev,pending]
      unfold admissible
      have noQ : ¬ ((a.old = 7 ∨ a.old = 6) ∧ a.new = 5) := by omega
      cases eq : pending a.tid xs with
      | false =>
        by_cases win : (a.old = 3 ∨ a.old = 2) ∧ a.new = 1
        · rcases win with ⟨e|e,f⟩ <;> simp [e,f] <;> omega
        · by_cases mark : a.old = 1 ∧ a.new = 5
          · simp [eq,mark.1,mark.2] at ok ⊢
            all_goals omega
          · simp [eq,win,noQ,mark] at ok
      | true =>
        by_cases out : a.new = 0 ∨ a.new = 2
        · rcases out with e|e <;> simp [eq,e,old]
        · simp [eq,out] at ok
    refine ⟨⟨v,step.1⟩,?_⟩
    intro u
    by_cases e : a.tid = u
    · subst u
      exact step.2
    · simpa [thread,pending,e] using prev u

-- One terminal acquire per selected reader. The index is in modification
-- order, newest first. A return by the initializer is outside this case.
structure Observation where
  tid : Nat
  index : Nat
  value : Nat

def ReadsFrom (xs : List Rmw) (r : Observation) :=
  ∃ w, xs[r.index]? = some w ∧ r.value = w.new

theorem actualSource {xs : List Rmw} {r : Observation}
    (ord : predecessor xs) (ctrl : LocalOK xs)
    (rf : ReadsFrom xs r) (done : r.value = 0) :
    r.index = 0 ∧ ∃ p, Runs xs.reverse (current xs) p ∧ p r.tid = .loaded r.value := by
  have v := (projectMO ord ctrl).1
  obtain ⟨w,atW,eq⟩ := rf
  have zero : w.new = 0 := eq.symm.trans done
  have mem := List.mem_of_getElem? atW
  constructor
  · cases k : r.index with
    | zero => rfl
    | succ i =>
      cases xs with
      | nil => simp at atW
      | cons a xs =>
        rw [k,List.getElem?_cons_succ] at atW
        change valid xs ∧ admissible a xs at v
        obtain ⟨p,h,hs,_⟩ := derive v.1
        obtain ⟨ts,ex,hm⟩ := simulate h
        obtain ⟨o,chain,ht⟩ := exclusion ex
        have found : w ∈ xs.reverse.filter (fun b => b.new == 0) :=
          List.mem_filter.mpr ⟨List.mem_reverse.mpr (List.mem_of_getElem? atW),by simp [zero]⟩
        rcases unique_source chain with ⟨z,rfl,_⟩ | ⟨_,empty⟩
        · have free : ¬ owns (p a.tid) := by rw [hm,ht]; simp
          have no : pending a.tid xs ≠ true := fun e => free (.inl ((hs _).mpr e))
          unfold admissible at v
          omega
        · rw [empty] at found
          contradiction
  · rw [done]
    exact completed_read v ⟨w,mem,zero⟩ r.tid

#print axioms suffix
#print axioms reachable
#print axioms projectMO
#print axioms actualSource
end P518
