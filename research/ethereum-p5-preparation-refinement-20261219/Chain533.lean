import Owner533

namespace Chain533
open Operational533 Owner533 Observation532 Coherence532 Sources531 P521

def ev (p : Schedule) (n i : Nat) :=
  event (model (project p n)) (occurrence (project p n) i)

theorem member {p : Schedule} {n i : Nat} (lt : i < n) :
    occurrence (project p n) i ∈ (model (project p n)).events :=
  List.mem_map.mpr ⟨i,List.mem_range.mpr lt,rfl⟩

theorem completed {p : Schedule} {n i : Nat} (ok : legal p n = true) (lt : i < n)
    (read : (p i).kind = .load) (zero : (observe p i).seen = 0) :
    ∃ c r, c < r ∧ r < i ∧ owner p r = some c ∧ (p c).tid = (p r).tid ∧
      classify (p c).kind = .claim ∧ (p r).kind = .swap 0 ∧
      src p i = some r ∧ rf (ev p n r) (ev p n i) ∧ sw (ev p n r) (ev p n i) ∧
      ∀ w < n, rf (ev p n w) (ev p n i) → w = r := by
  have raw := (Bool.and_eq_true_iff.mp ok).1
  have admissible := permitted (laws raw)
  cases eq : src p i with
  | none => simp [observe,eq] at zero
  | some r =>
    have seen : output (p r).kind = 0 := by simpa [observe,eq] using zero
    have mem : r ∈ history p i := by
      unfold src at eq
      split at eq
      · contradiction
      · exact List.mem_of_getElem? eq
    obtain ⟨inRange,modified⟩ := List.mem_filter.mp mem
    have earlier := List.mem_range.mp inRange
    have before := Nat.lt_trans earlier lt
    have siteOk := (step raw before).2.2.2
    have rel : (p r).kind = .swap 0 := by
      unfold Operational533.modifying at modified
      cases k : (p r).kind <;> simp [k,allowed,changes,output] at modified siteOk seen ⊢ <;> grind
    have release : classify (p r).kind = .publish := by rw [rel]; rfl
    obtain ⟨c,prior,held,same,claim⟩ := sameThread ok before (.inr release)
    have edge : rf (ev p n r) (ev p n i) := by
      apply (exactRF admissible (member before) (member lt)).mpr
      exact ⟨by change Translate529.writes (classify (p r).kind) = true; rw [release]; rfl,eq⟩
    refine ⟨c,r,prior,earlier,held,same,claim,rel,rfl,edge,?_,?_⟩
    · refine ⟨edge.1,?_,?_,Nat.le_of_eq edge.2.1⟩
      · change Translate529.giveOrder (classify (p r).kind) = true
        rw [release]; rfl
      · change Translate529.takeOrder (classify (p i).kind) = true
        rw [read]; rfl
    · intro w hw other
      have q := ((exactRF admissible (member hw) (member lt)).mp other).2
      exact Option.some.inj (Eq.trans (show some w = src p i from q.symm) eq)

#print axioms member
#print axioms completed
end Chain533
