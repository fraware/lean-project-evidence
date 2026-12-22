import Order516
namespace P516
open NativeVm.Transcript P510 P511 P511.Futex P515

-- A projection of the call-only path. Successful RMWs read the immediately
-- preceding modification. A guard may only be spent by its holder. Tickets
-- form a list with no a priori bound. Silent observations may be stale.
inductive Exec : List Rmw → Nat → List Nat → Prop where
  | initial : Exec [] 3 []
  | claim {xs x tickets} (u : Nat) (h : Exec xs x tickets)
      (branch : x = 3 ∨ x = 2) :
      Exec (xs ++ [⟨u,x,1⟩]) 1 (u :: tickets)
  | mark {xs tickets} (u : Nat) (h : Exec xs 1 tickets) (free : u ∉ tickets) :
      Exec (xs ++ [⟨u,1,5⟩]) 5 tickets
  | drop {xs x tickets} (u y : Nat) (h : Exec xs x tickets)
      (owns : u ∈ tickets) (outcome : y = 2 ∨ y = 0) :
      Exec (xs ++ [⟨u,x,y⟩]) y (tickets.erase u)
  | observe {xs x tickets} (observed : Nat) (h : Exec xs x tickets) :
      Exec xs x tickets

theorem guard_shape {xs x o} (h : Chain xs x o) :
    (o = none ∧ (x = 0 ∨ x = 2 ∨ x = 3)) ∨ (∃ t, o = some t ∧ (x = 1 ∨ x = 5)) := by
  cases h with
  | start => exact .inl ⟨rfl,.inr (.inr rfl)⟩
  | win t => exact .inr ⟨t,rfl,.inl rfl⟩
  | queue => exact .inr ⟨_,rfl,.inr rfl⟩
  | finish y _ _ outcome =>
    left
    exact ⟨rfl,by omega⟩

theorem exclusion {xs x tickets} (h : Exec xs x tickets) :
    ∃ o, Chain xs x o ∧ tickets = o.toList := by
  induction h with
  | initial => exact ⟨none,.start,rfl⟩
  | claim u _ branch ih =>
    obtain ⟨o,prev,eq⟩ := ih
    rcases guard_shape prev with ⟨rfl,_⟩ | ⟨_,_,busy⟩
    · rw [eq]
      exact ⟨some u,.win u prev branch,rfl⟩
    · omega
  | mark u _ free ih =>
    obtain ⟨o,prev,eq⟩ := ih
    rcases guard_shape prev with ⟨_,bad⟩ | ⟨t,rfl,_⟩
    · omega
    · rw [eq] at free
      have ne : t ≠ u := fun e => free (by rw [e]; exact List.mem_cons_self)
      exact ⟨some t,.queue u prev ne,eq⟩
  | drop u y _ owns outcome ih =>
    obtain ⟨o,prev,eq⟩ := ih
    rw [eq] at owns ⊢
    rcases guard_shape prev with ⟨rfl,_⟩ | ⟨t,rfl,busy⟩
    · simp at owns
    · have e : u = t := List.mem_singleton.mp owns
      subst u
      exact ⟨none,.finish y prev busy outcome,by simp⟩
  | observe _ _ ih => exact ih

variable {M : Type} {g : Guest} {ops : Ops M} {b : Buffer}
  (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)

theorem projection {xs x tickets} (h : Exec xs x tickets)
    {w : Rmw} (rf : w ∈ xs) (seen : w.new = 0) (ts : List Nat) :
    tickets = [] ∧ xs.getLast? = some w ∧
    replayOps hl hw (.free false) (xs.flatMap encode ++ ts.map acq) = some (.complete b) := by
  obtain ⟨o,chain,eq⟩ := exclusion h
  have found : w ∈ xs.filter (fun a => a.new == 0) := List.mem_filter.mpr ⟨rf,by simp [seen]⟩
  rcases unique_source chain with ⟨_,rfl,_⟩ | ⟨_,empty⟩
  · exact ⟨eq,P516.project hl hw chain rf seen ts⟩
  · rw [empty] at found
    contradiction

#print axioms guard_shape
#print axioms exclusion
#print axioms projection
end P516
