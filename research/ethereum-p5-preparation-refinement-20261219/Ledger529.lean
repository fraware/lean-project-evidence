import Translate529
namespace Ledger529

-- Projection of the audit allocator's SeqCst cells, generalized to
-- unbounded tickets. Split reservation and publication to permit races.
structure Ledger where
  next : Nat
  cell : Nat → Option Nat
  pending : Nat → Bool

inductive Op where
  | reserve
  | publish (ticket base : Nat)
  | clear (ticket : Nat)

def step (s : Ledger) : Op → Ledger
  | .reserve => ⟨s.next + 1, s.cell, fun i => if i = s.next then true else s.pending i⟩
  | .publish k base =>
    if k < s.next ∧ s.pending k = true then
      ⟨s.next, fun i => if i = k then some base else s.cell i,
        fun i => if i = k then false else s.pending i⟩
    else s
  | .clear k => {s with cell := fun i => if i = k then none else s.cell i}

def run (s : Ledger) (ops : List Op) := ops.foldl step s

def Issued (s : Ledger) (i : Nat) := i < s.next ∧ s.pending i = false

theorem issue (s : Ledger) (p : Nat) :
    let t := step (step s .reserve) (.publish s.next p)
    Issued t s.next ∧ t.cell s.next = some p := by
  simp [step,Issued]

theorem single {s : Ledger} {i : Nat} (h : Issued s i) (op : Op) :
    Issued (step s op) i ∧
    ((step s op).cell i = s.cell i ∨ (step s op).cell i = none) := by
  obtain ⟨lt,done⟩ := h
  cases op with
  | reserve =>
    simp [step,Issued,Nat.ne_of_lt lt,done,Nat.lt_succ_of_lt lt]
  | publish k p =>
    by_cases same : i = k
    · subst k
      simp [step,done,Issued,lt]
    · by_cases ok : k < s.next ∧ s.pending k = true
      · simp [step,ok,Issued,same,lt,done]
      · simp [step,ok,Issued,lt,done]
  | clear k =>
    by_cases same : i = k
    · subst k
      simp [step,Issued,lt,done]
    · simp [step,Issued,lt,done,same]

theorem monotone {s : Ledger} {i : Nat} (h : Issued s i) (ops : List Op) :
    Issued (run s ops) i ∧
    ((run s ops).cell i = s.cell i ∨ (run s ops).cell i = none) := by
  induction ops generalizing s with
  | nil => exact ⟨h,Or.inl rfl⟩
  | cons op tail ih =>
    obtain ⟨hs,one⟩ := single h op
    obtain ⟨ht,many⟩ := ih hs
    refine ⟨ht,?_⟩
    change (run (step s op) tail).cell i = _ ∨ (run (step s op) tail).cell i = _
    grind

-- Any two successful observations of an issued ticket exclude a deallocation
-- at every intermediate cut, even with numeric address reuse elsewhere.
theorem continuous {s : Ledger} {i p q : Nat} (h : Issued s i)
    (first : s.cell i = some p) (xs ys : List Op)
    (last : (run s (xs ++ ys)).cell i = some q) :
    p = q ∧ (run s xs).cell i = some p := by
  have final : (run (run s xs) ys).cell i = some q := by
    simpa only [run,List.foldl_append] using last
  obtain ⟨hm,mid⟩ := monotone h xs
  have endState := (monotone hm ys).2
  grind

#print axioms issue
#print axioms single
#print axioms monotone
#print axioms continuous
end Ledger529

namespace Translate529
instance guardDec (n : Nat) (a : Op) : Decidable (guard n a) := by
  cases a <;> simp only [guard] <;> infer_instance

-- A small independent fixture also exercises a failed comparison and retry.
def testRows : List Action := [
  ⟨0,0,0,.claim⟩, ⟨1,1,1,.failedClaim⟩, ⟨2,0,1,.unwind⟩,
  ⟨3,1,2,.claim⟩, ⟨4,1,3,.publish⟩, ⟨5,2,4,.load⟩]
def testValues : Nat → Nat
  | 0 => 3
  | 1 | 3 => 1
  | 2 => 2
  | _ => 0
theorem testRanked : Ranked testRows testValues := by
  constructor <;> decide +kernel
#print axioms testRanked
end Translate529
