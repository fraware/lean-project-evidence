import Arena516
namespace P517
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516

-- A thread caches its last observation. Both polling and failed CAS
-- may update it. We deliberately allow stale values from any old write.
inductive PC where
  | polling | loaded (value : Nat) | holding | initialized | returned
  deriving DecidableEq

def owns (p : PC) := p = .holding ∨ p = .initialized
abbrev Threads := Nat → PC
def setPC (p : Threads) (t : Nat) (v : PC) : Threads :=
  fun i => if i = t then v else p i

inductive Runs : List Rmw → Nat → Threads → Prop where
  | start : Runs [] 3 (fun _ => .polling)
  | read {xs x p} (u y : Nat) (prev : Runs xs x p)
      (can : ¬ owns (p u)) (source : y = 3 ∨ ∃ a ∈ xs, a.new = y) :
      Runs xs x (setPC p u (.loaded y))
  | claim {xs x p} (u : Nat) (prev : Runs xs x p)
      (cas : p u = .loaded x) (branch : x = 3 ∨ x = 2) :
      Runs (xs ++ [⟨u,x,1⟩]) 1 (setPC p u .holding)
  | mark {xs p} (u : Nat) (prev : Runs xs 1 p) (cas : p u = .loaded 1) :
      Runs (xs ++ [⟨u,1,5⟩]) 5 (setPC p u .polling)
  | fill {xs x p} (u : Nat) (prev : Runs xs x p) (guarded : p u = .holding) :
      Runs xs x (setPC p u .initialized)
  | panic {xs x p} (u : Nat) (prev : Runs xs x p) (guarded : p u = .holding) :
      Runs (xs ++ [⟨u,x,2⟩]) 2 (setPC p u .polling)
  | publish {xs x p} (u : Nat) (prev : Runs xs x p) (ready : p u = .initialized) :
      Runs (xs ++ [⟨u,x,0⟩]) 0 (setPC p u .returned)

def Match (p : Threads) (ts : List Nat) := ∀ u, owns (p u) ↔ u ∈ ts

theorem unowned {ts : List Nat} {p : Threads} (matchPC : Match p ts)
    {u : Nat} {v : PC} (old : ¬ owns (p u)) (new : ¬ owns v) :
    Match (setPC p u v) ts := by
  intro i
  by_cases e : i = u
  · subst i
    simpa [setPC,new] using (show u ∉ ts from fun a => old ((matchPC u).mpr a))
  · simpa [setPC,e] using matchPC i

theorem spend {xs x ts p} (exec : Exec xs x ts) (matchPC : Match p ts)
    {u : Nat} {v : PC} (old : owns (p u)) (new : ¬ owns v) :
    Match (setPC p u v) (ts.erase u) := by
  have mem := (matchPC u).mp old
  obtain ⟨o,_,eq⟩ := exclusion exec
  subst ts
  cases o with
  | none => simp at mem
  | some t =>
    have e : u = t := List.mem_singleton.mp mem
    subst t
    intro i
    by_cases h : i = u
    · simp [setPC,h,new]
    · simpa [setPC,h] using matchPC i

theorem simulate {xs x p} (h : Runs xs x p) : ∃ ts, Exec xs x ts ∧ Match p ts := by
  induction h with
  | start => exact ⟨[], .initial, by simp [Match,owns]⟩
  | read u y _ can _ ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    exact ⟨ts,.observe y ex,unowned hp can (by simp [owns])⟩
  | claim u _ cas branch ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    refine ⟨_,.claim u ex branch,?_⟩
    intro i
    by_cases e : i = u
    · simp [setPC,e,owns]
    · simpa [setPC,e] using hp i
  | mark u _ cas ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    have free : u ∉ ts := by
      intro a
      have hh := (hp u).mpr a
      simp [cas,owns] at hh
    exact ⟨ts,.mark u ex free,unowned hp (by rw [cas]; simp [owns]) (by simp [owns])⟩
  | fill u _ guarded ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    refine ⟨ts,ex,?_⟩
    intro i
    by_cases e : i = u
    · subst i
      simpa [setPC,guarded,owns] using hp u
    · simpa [setPC,e] using hp i
  | panic u _ guarded ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    exact ⟨_,.drop u 2 ex ((hp u).mp (.inl guarded)) (.inl rfl),
      spend ex hp (.inl guarded) (by simp [owns])⟩
  | publish u _ ready ih =>
    obtain ⟨ts,ex,hp⟩ := ih
    exact ⟨_,.drop u 0 ex ((hp u).mp (.inr ready)) (.inr rfl),
      spend ex hp (.inr ready) (by simp [owns])⟩

theorem observed_zero {xs x p} (h : Runs xs x p) (u : Nat) (read : p u = .loaded 0) :
    ∃ a ∈ xs, a.new = 0 := by
  induction h with
  | start => cases read
  | read t y _ _ src ih =>
    by_cases e : u = t
    · simp [setPC,e] at read
      subst y
      exact src.resolve_left (by decide)
    · exact ih (by simpa [setPC,e] using read)
  | fill t _ _ ih =>
    by_cases e : u = t
    · simp [setPC,e] at read
    · exact ih (by simpa [setPC,e] using read)
  | claim t _ _ _ ih | mark t _ _ ih | panic t _ _ ih | publish t _ _ ih =>
    by_cases e : u = t
    · simp [setPC,e] at read
    · obtain ⟨a,ha,zero⟩ := ih (by simpa [setPC,e] using read)
      exact ⟨a,List.mem_append.mpr (.inl ha),zero⟩

#print axioms unowned
#print axioms spend
#print axioms simulate
#print axioms observed_zero
end P517
