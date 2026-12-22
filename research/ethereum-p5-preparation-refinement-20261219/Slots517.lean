import Tree515
namespace P517

-- Contents are indexed by physical slot. Only the live prefix owns its
-- payloads. Alpha can encode an allocation identity and a drop obligation.
variable {α : Type}

def moveRight (a : Nat → α) (n i j : Nat) :=
  if i < j ∧ j ≤ n then a (j-1) else a j

def insertAt (a : Nat → α) (n i : Nat) (v : α) (j : Nat) :=
  if j = i then v else moveRight a n i j

def moveSuffix (a spare : Nat → α) (n start j : Nat) :=
  if start+j < n then a (start+j) else spare j

def Unique (a : Nat → α) (n : Nat) :=
  ∀ i j, i < n → j < n → a i = a j → i = j

theorem shiftLaws (a : Nat → α) (v : α) {n i : Nat} (hi : i ≤ n) :
    insertAt a n i v i = v ∧
    (∀ j, j < n → insertAt a n i v (if j < i then j else j+1) = a j) ∧
    (∀ j, n < j → insertAt a n i v j = a j) := by
  refine ⟨by simp [insertAt],?_,?_⟩
  · intro j hj
    unfold insertAt moveRight
    split_ifs <;> first | rfl | omega
  · intro j hj
    simp [insertAt,moveRight,show j ≠ i by omega,show ¬ j ≤ n by omega]

theorem uniqueShift {a : Nat → α} {v : α} {n i : Nat} (hi : i ≤ n)
    (live : Unique a n) (fresh : ∀ j, j < n → a j ≠ v) :
    Unique (insertAt a n i v) (n+1) := by
  intro j k hj hk eq
  unfold insertAt moveRight at eq
  split_ifs at eq <;> first
    | omega
    | exact False.elim (fresh _ (by omega) eq)
    | exact False.elim (fresh _ (by omega) eq.symm)
    | have h := live _ _ (by omega) (by omega) eq; omega

-- Pre-insertion separator in alloc, followed by the post-insertion
-- separator in the functional tree. The incoming slot never owns the pivot.
def oldPivot (i : Nat) := if i < 5 then 4 else if i ≤ 6 then 5 else 6

theorem indexLaw (i : Nat) (hi : i ≤ 11) :
    P515.pivot i = (if i ≤ oldPivot i then oldPivot i + 1 else oldPivot i) ∧
    5 ≤ P515.pivot i ∧ P515.pivot i ≤ 6 ∧ i ≠ P515.pivot i := by
  unfold oldPivot P515.pivot
  split_ifs <;> omega

-- The old separator is moved to the parent. The suffix is copied to
-- separate storage. Only one side receives the incoming item.
def splitPage (a spare : Nat → α) (i : Nat) (v : α) (j : Nat) : α :=
  let p := oldPivot i
  let r := moveSuffix a spare 11 (p+1)
  if i ≤ p then
    if j < p+1 then insertAt a p i v j
    else if j = p+1 then a p else r (j-(p+2))
  else
    if j < p then a j
    else if j = p then a p else insertAt r (10-p) (i-(p+1)) v (j-(p+1))

set_option maxHeartbeats 1500000 in
theorem splitExact (a spare : Nat → α) (v : α) {i j : Nat} (hi : i ≤ 11) (hj : j < 12) :
    splitPage a spare i v j = insertAt a 11 i v j := by
  have bound : oldPivot i ≤ 6 := by unfold oldPivot; split_ifs <;> omega
  unfold splitPage
  dsimp only
  unfold insertAt moveRight moveSuffix
  split_ifs <;> first | rfl | omega | exact congrArg a (by omega)

theorem splitUnique {a : Nat → α} (spare : Nat → α) {v : α} {i : Nat}
    (hi : i ≤ 11) (live : Unique a 11) (fresh : ∀ j, j < 11 → a j ≠ v) :
    Unique (splitPage a spare i v) 12 := by
  intro j k hj hk e
  rw [splitExact a spare v hi hj, splitExact a spare v hi hk] at e
  exact uniqueShift hi live fresh j k hj hk e

#print axioms shiftLaws
#print axioms uniqueShift
#print axioms indexLaw
#print axioms splitExact
#print axioms splitUnique
end P517
