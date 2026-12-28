import Visibility528
namespace Translate529
open P521

-- The raw input contains source ranks in the modification order of ONE word.
-- Values and ordering modes are reconstructed. No global observer order.
inductive Op where
  | load | failedClaim | failedQueue | claim | enqueue | unwind | publish
  deriving DecidableEq

structure Action where
  stamp : Nat
  thread : Nat
  rank : Nat
  op : Op
  deriving DecidableEq

def writes : Op → Bool
  | .load | .failedClaim | .failedQueue => false
  | _ => true

def takeOrder : Op → Bool
  | .enqueue | .unwind | .publish => false
  | _ => true

def giveOrder : Op → Bool
  | .unwind | .publish => true
  | _ => false

def result (old : Nat) : Op → Nat
  | .claim => if old < 4 then 1 else 5
  | .enqueue => old + 4
  | .unwind => 2
  | _ => 0

def guard (old : Nat) : Op → Prop
  | .claim => old = 2 ∨ old = 3 ∨ old = 6 ∨ old = 7
  | .enqueue => old = 1 ∨ old = 2 ∨ old = 3
  | .unwind | .publish => old = 1 ∨ old = 5
  | _ => True

def rankAfter (x : Action) := x.rank + (if writes x.op then 1 else 0)

def emit (value : Nat → Nat) (x : Action) : Event :=
  ⟨x.stamp, x.thread, x.rank, writes x.op, takeOrder x.op, giveOrder x.op,
    value x.rank, result (value x.rank) x.op⟩

-- The source supplies a single modification order with immediate RMW
-- predecessors and per-thread coherence. No bound on failures or retries.
structure Ranked (xs : List Action) (value : Nat → Nat) : Prop where
  initial : value 0 = 3
  ids : (xs.map Action.stamp).Nodup
  unique : ((xs.filter (fun x => writes x.op)).map rankAfter).Nodup
  predecessor : ∀ x ∈ xs, x.rank = 0 ∨
    ∃ y ∈ xs, writes y.op = true ∧ rankAfter y = x.rank
  step : ∀ x ∈ xs, writes x.op = true →
    value (rankAfter x) = result (value x.rank) x.op
  legal : ∀ x ∈ xs, guard (value x.rank) x.op
  localRank : ∀ x ∈ xs, ∀ y ∈ xs, x.thread = y.thread →
    x.stamp < y.stamp → rankAfter x ≤ y.rank

variable {xs : List Action} {v : Nat → Nat}

theorem keys (xs : List Action) (v : Nat → Nat) :
    (((xs.map (emit v)).filter Event.writes).map finish) =
    (xs.filter (fun x => writes x.op)).map rankAfter := by
  induction xs with
  | nil => rfl
  | cons x tail ih =>
    rw [List.map_cons,List.filter_cons,List.filter_cons]
    have eq : (emit v x).writes = writes x.op := rfl
    rw [eq]
    cases writes x.op <;> simp [ih]
    rfl

theorem modes {a : Op} {old : Nat} (h : guard old a) :
    (writes a = true → old ≠ 0) ∧
    (writes a = true → result old a = 0 → giveOrder a = true) ∧
    (old = 0 → takeOrder a = true) := by
  cases a <;> simp [guard,writes,result,giveOrder,takeOrder] at * <;> grind

theorem translate (e : Ranked xs v) : Visibility528.Execution (xs.map (emit v)) := by
  constructor
  · apply coherence
    apply List.all_eq_true.mpr
    intro a ha
    apply List.all_eq_true.mpr
    intro b hb
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    obtain ⟨y,hy,rfl⟩ := List.mem_map.mp hb
    by_cases same : x.thread = y.thread
    · by_cases order : x.stamp < y.stamp
      · have bound : finish (emit v x) ≤ (emit v y).src := e.localRank x hx y hy same order
        simp [bound]
      · simp [emit,order]
    · simp [emit,same]
  · simpa only [List.map_map,Function.comp_def,emit] using e.ids
  · rw [keys]
    exact e.unique
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    rcases e.predecessor x hx with init | ⟨y,hy,w,eq⟩
    · exact .inl ⟨init,show v x.rank = 3 by rw [init,e.initial]⟩
    · exact .inr ⟨emit v y,List.mem_map.mpr ⟨y,hy,rfl⟩,w,eq,
        (e.step y hy w).symm.trans (congrArg v eq)⟩
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    exact (modes (e.legal x hx)).1
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    exact (modes (e.legal x hx)).2.1
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    exact (modes (e.legal x hx)).2.2

theorem publication (e : Ranked xs v) {x y : Action} (hx : x ∈ xs) (hy : y ∈ xs)
    (dx : v x.rank = 0) (dy : v y.rank = 0) :
    let g := xs.map (emit v)
    x.rank = y.rank ∧ ∃ w ∈ g, rf w (emit v x) ∧ rf w (emit v y) ∧
      HB g w (emit v x) ∧ HB g w (emit v y) := by
  obtain ⟨ok,n,p⟩ := Visibility528.projection (translate e)
  exact P521.samePublication (x := emit v x) (y := emit v y) ok n p
    (List.mem_map.mpr ⟨x,hx,rfl⟩) (List.mem_map.mpr ⟨y,hy,rfl⟩) dx dy

#print axioms keys
#print axioms modes
#print axioms translate
#print axioms publication
end Translate529
