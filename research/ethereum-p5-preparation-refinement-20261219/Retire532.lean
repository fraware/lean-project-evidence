import Borrow532
namespace Borrow532
open Ledger529

def Retired (s : Heap) (k : Nat) := Issued s.ledger k ∧ s.ledger.cell k = none

variable {s t : Heap} {k p n : Nat}

theorem retire (issued : Issued s.ledger k)
    (ok : tick s (.free k p n) = some t) : Retired t k := by
  simp only [tick] at ok
  split at ok
  · cases ok
    exact ⟨issued,by simp [step]⟩
  · contradiction

theorem remains {e : Event} (old : Retired s k) (ok : tick s e = some t) :
    Retired t k := by
  obtain ⟨⟨lt,pending⟩,gone⟩ := old
  cases e with
  | alloc p n =>
    simp only [tick] at ok
    split at ok
    · cases ok
      simp [Retired,Ledger529.Issued,Ledger529.step,Nat.ne_of_lt lt,
        Nat.lt_succ_of_lt lt,pending,gone]
    · contradiction
  | free j p n =>
    simp only [tick] at ok
    split at ok
    · cases ok
      exact ⟨⟨lt,pending⟩,by simp [Ledger529.step,gone]⟩
    · contradiction
  | borrow j p n id =>
    simp only [tick] at ok
    split at ok
    · cases ok; exact ⟨⟨lt,pending⟩,gone⟩
    · contradiction
  | finish j id =>
    simp only [tick] at ok
    split at ok
    · cases ok; exact ⟨⟨lt,pending⟩,gone⟩
    · contradiction

theorem neverReissued {xs : List Event} (h : Retired s k)
    (ok : exec s xs = some t) : Retired t k := by
  induction xs generalizing s with
  | nil => simp [exec] at ok; exact ok ▸ h
  | cons a xs ih =>
    cases st : tick s a with
    | none => simp [exec,st] at ok
    | some u => exact ih (remains h st) (by simpa [exec,st] using ok)

theorem noStaleBorrow {u : Heap} {xs : List Event}
    (issued : Issued s.ledger k) (release : tick s (.free k p n) = some t)
    (later : exec t xs = some u) (addr len id : Nat) :
    tick u (.borrow k addr len id) = none := by
  have gone := (neverReissued (retire issued release) later).2
  simp [tick,gone]

#print axioms retire
#print axioms remains
#print axioms neverReissued
#print axioms noStaleBorrow
end Borrow532
