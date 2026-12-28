import Ledger529

namespace Borrow532
open Ledger529

-- Zero-based ledger indices. Allocation identities are never recycled.
structure Heap where
  ledger : Ledger
  extent : Nat → Nat
  loans : Nat → List Nat

def empty : Heap := ⟨⟨0,fun _ => none,fun _ => false⟩,fun _ => 0,fun _ => []⟩

inductive Event where
  | alloc (base size : Nat)
  | free (k p n : Nat)
  | borrow (k p n id : Nat)
  | finish (k id : Nat)
  deriving DecidableEq

def update (s : Heap) (k : Nat) (ids : List Nat) : Heap :=
  {s with loans := fun j => if j = k then ids else s.loans j}

def separate (s : Heap) (p n : Nat) : Bool :=
  (List.range s.ledger.next).all fun j =>
    match s.ledger.cell j with
    | none => true
    | some q => decide (p + n ≤ q ∨ q + s.extent j ≤ p)

def tick (s : Heap) : Event → Option Heap
  | .alloc p n =>
    if p > 0 ∧ n > 0 ∧ p % 8 = 0 ∧ n % 8 = 0 ∧ n < 2^63 ∧
        p + n ≤ 2^64 ∧ separate s p n = true then
      let k := s.ledger.next
      some ⟨step (step s.ledger .reserve) (.publish k p),
        (fun j => if j = k then n else s.extent j),
        (fun j => if j = k then [] else s.loans j)⟩
    else none
  | .free k p n =>
    if s.ledger.cell k = some p ∧ s.extent k = n ∧ s.loans k = [] then
      some {s with ledger := step s.ledger (.clear k)} else none
  | .borrow k p n id =>
    if s.ledger.cell k = some p ∧ s.extent k = n ∧ id ∉ s.loans k then
      some (update s k (id :: s.loans k)) else none
  | .finish k id =>
    if id ∈ s.loans k then some (update s k ((s.loans k).filter (· != id))) else none

def exec (s : Heap) : List Event → Option Heap
  | [] => some s
  | a::as => (tick s a).bind fun t => exec t as

def Holds (s : Heap) (k p n id : Nat) : Prop :=
  Issued s.ledger k ∧ s.ledger.cell k = some p ∧ s.extent k = n ∧ id ∈ s.loans k

variable {s t : Heap} {k p n id : Nat}

theorem create (ok : tick s (.alloc p n) = some t) :
    Issued t.ledger s.ledger.next ∧ t.ledger.cell s.ledger.next = some p ∧
    t.extent s.ledger.next = n ∧ t.loans s.ledger.next = [] := by
  simp only [tick] at ok
  split at ok
  · cases ok
    exact ⟨(issue _ _).1,(issue _ _).2,by simp,by simp⟩
  · contradiction

theorem obtainLoan (issued : Issued s.ledger k)
    (ok : tick s (.borrow k p n id) = some t) : Holds t k p n id := by
  simp only [tick] at ok
  split at ok
  · rename_i h
    cases ok
    exact ⟨issued,h.1,h.2.1,by simp [update]⟩
  · contradiction

theorem retain {a : Event} (live : Holds s k p n id)
    (ok : tick s a = some t) (keep : a ≠ .finish k id) : Holds t k p n id := by
  obtain ⟨⟨lt,pend⟩,atP,size,loan⟩ := live
  cases a with
  | alloc q b =>
    simp only [tick] at ok
    split at ok
    · cases ok
      simp [Holds,Issued,step,Nat.ne_of_lt lt,pend,atP,size,loan,Nat.lt_succ_of_lt lt]
    · contradiction
  | free j q b =>
    simp only [tick] at ok
    split at ok
    · rename_i good
      have ne : k ≠ j := by
        intro e
        subst j
        simp [good.2.2] at loan
      cases ok
      simp [Holds,Issued,step,ne,lt,pend,atP,size,loan]
    · contradiction
  | borrow j q b other =>
    simp only [tick] at ok
    split at ok
    · cases ok
      refine ⟨⟨lt,pend⟩,atP,size,?_⟩
      by_cases e : k = j
      · subst j; simp [update,loan]
      · simp [update,e,loan]
    · contradiction
  | finish j other =>
    simp only [tick] at ok
    split at ok
    · cases ok
      refine ⟨⟨lt,pend⟩,atP,size,?_⟩
      by_cases e : k = j
      · subst j
        have ne : id ≠ other := by intro eq; subst other; exact keep rfl
        simp [update,loan,ne]
      · simp [update,e,loan]
    · contradiction

theorem continuous {xs : List Event} (h : Holds s k p n id)
    (ok : exec s xs = some t) (keep : Event.finish k id ∉ xs) : Holds t k p n id := by
  induction xs generalizing s with
  | nil => simp [exec] at ok; exact ok ▸ h
  | cons a xs ih =>
    cases st : tick s a with
    | none => simp [exec,st] at ok
    | some u =>
      exact ih (retain h st (by intro eq; subst a; simp at keep))
        (by simpa [exec,st] using ok) (by intro inside; exact keep (List.mem_cons_of_mem _ inside))

def overlap : List Event := [.alloc 4096 64,.borrow 0 4096 64 1,.borrow 0 4096 64 2]
def reuse := overlap ++ [.finish 0 1,.finish 0 2,.free 0 4096 64,.alloc 4096 64]

theorem controls :
    (exec empty (reuse ++ [.borrow 1 4096 64 1])).isSome = true ∧
    (exec empty (reuse ++ [.borrow 0 4096 64 1])).isSome = false ∧
    (exec empty (overlap ++ [.finish 0 1,.free 0 4096 64])).isSome = false ∧
    (exec empty (overlap ++ [.alloc 4152 8])).isSome = false ∧
    (exec empty (overlap ++ [.alloc 4160 8])).isSome = true := by decide +kernel

#print axioms create
#print axioms obtainLoan
#print axioms retain
#print axioms continuous
#print axioms controls
end Borrow532
