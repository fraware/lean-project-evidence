import Init534

namespace Generation535
open Storage533 Borrow532 Init534
set_option maxHeartbeats 4000000

-- One-based result of the audit wrapper's position search, zero on miss.
-- Restrict to the tracked layout and a quiescent snapshot of the cells.
def scan (h : Heap) (p : Nat) : Nat → Nat
  | 0 => 0
  | j+1 =>
    let found := scan h p j
    if found ≠ 0 then found else if h.ledger.cell j = some p then j+1 else 0

def lookup (h : Heap) (p size : Nat) :=
  if p = 0 ∨ size ≠ 9207808 then 0 else scan h p 256

def First (h : Heap) (k p : Nat) := ∀ j < k, h.ledger.cell j ≠ some p
def Positive (h : Heap) := ∀ j < h.ledger.next, ∀ b, h.ledger.cell j = some b → 0 < h.extent j

variable {s u t : Memory} {k p n id : Nat} {xs : List UInt64}

theorem position {h : Heap} (first : First h k p) (hit : h.ledger.cell k = some p)
    (lim : k < 256) : scan h p 256 = k+1 := by
  have noneBefore (i : Nat) (le : i ≤ k) : scan h p i = 0 := by
    induction i with
    | zero => rfl
    | succ i ih => simp [scan,ih (by omega),first i (by omega)]
  have found (i : Nat) (le : k+1 ≤ i) : scan h p i = k+1 := by
    induction le with
    | refl => simp [scan,noneBefore k (by omega),hit]
    | step _ ih => simp [scan,ih]
  exact found 256 lim

theorem preserve {e : Effect} (first : First s.heap k p) (le : k ≤ s.heap.ledger.next)
    (ok : advance s e = some t) : First t.heap k p := by
  intro j hj
  have old := first j hj
  have ne : j ≠ s.heap.ledger.next := by omega
  cases e with
  | write a b i v =>
    simp only [advance] at ok
    split at ok
    · cases ok; exact old
    · contradiction
  | life e =>
    cases e <;> simp only [advance,tick] at ok <;> split at ok <;>
      simp [Option.map] at ok <;> subst t <;>
      simp [change,update,Ledger529.step,ne,old] <;> split <;> simp_all

theorem stable {es : List Effect} (first : First s.heap k p) (live : Holds s.heap k p n id)
    (ok : Storage533.run s es = some t) (keep : Effect.life (.finish k id) ∉ es) :
    First t.heap k p ∧ Holds t.heap k p n id := by
  induction es generalizing s with
  | nil => simp [Storage533.run] at ok; subst t; exact ⟨first,live⟩
  | cons e es ih =>
    cases step : advance s e with
    | none => simp [Storage533.run,step] at ok
    | some a =>
      have next := immutable live step (by intro eq; subst e; simp at keep)
      exact ih (preserve first (Nat.le_of_lt live.1.1) step) next.1
        (by simpa [Storage533.run,step] using ok) (fun h => keep (List.mem_cons_of_mem _ h))

theorem identify {es : List Effect} (valid : Positive s.heap)
    (lim : s.heap.ledger.next < 256)
    (initOk : Storage533.run s (init s.heap.ledger.next p 9207808 id xs) = some u)
    (ok : Storage533.run u es = some t)
    (keep : Effect.life (.finish s.heap.ledger.next id) ∉ es) :
    lookup t.heap p 9207808 = s.heap.ledger.next+1 := by
  have fit := capacity initOk
  rw [exactInit] at initOk
  cases alloc : tick s.heap (.alloc p 9207808) with
  | none => simp [start,alloc] at initOk
  | some a =>
    have bounds : 0 < p ∧ separate s.heap p 9207808 = true := by
      simp only [tick] at alloc
      split at alloc
      · rename_i h; exact ⟨h.1,h.2.2.2.2.2.2⟩
      · contradiction
    have no : First s.heap s.heap.ledger.next p := by
      intro j hj same
      have positive := valid j hj p same
      have sep := List.all_eq_true.mp bounds.2 j (List.mem_range.mpr hj)
      simp [same] at sep
      omega
    cases loan : tick a (.borrow s.heap.ledger.next p 9207808 id) with
    | none => simp [start,alloc,fit,loan] at initOk
    | some b =>
      simp [start,alloc,fit,loan] at initOk
      subst u
      have afterAlloc : advance s (.life (.alloc p 9207808)) =
          some (change {s with heap := a} s.heap.ledger.next (fun _ => none)) := by
        simp [advance,alloc]
      have prior : First a s.heap.ledger.next p := preserve no (Nat.le_refl _) afterAlloc
      have priorB : First b s.heap.ledger.next p := by
        simp only [tick] at loan
        split at loan
        · cases loan; exact prior
        · contradiction
      obtain ⟨first,live⟩ := stable priorB (obtainLoan (create alloc).1 loan) ok keep
      simpa [lookup,Nat.ne_of_gt bounds.1] using position first live.2.1 lim

theorem borrowed {es : List Effect} (valid : Positive s.heap)
    (lim : s.heap.ledger.next < 256)
    (initOk : Storage533.run s (init s.heap.ledger.next p 9207808 id xs) = some u)
    (ok : Storage533.run u es = some t)
    (keep : Effect.life (.finish s.heap.ledger.next id) ∉ es)
    (i : Nat) (within : 8*(i+1) ≤ 9207808) :
    let j := lookup t.heap p 9207808 - 1
    fetch t (withAddr ⟨j,p⟩ (p+8*i)) j p 9207808 id i = xs[i]? := by
  rw [identify valid lim initOk ok keep]
  exact readBack initOk ok keep i within

#print axioms position
#print axioms preserve
#print axioms stable
#print axioms identify
#print axioms borrowed
end Generation535
