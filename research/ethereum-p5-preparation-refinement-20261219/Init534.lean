import Storage533
namespace Init534
open Storage533 Borrow532
set_option maxHeartbeats 3000000

def stores (k p i : Nat) : List UInt64 → List Effect
  | [] => []
  | v::vs => .write k p i v :: stores k p (i+1) vs

def init (k p n id : Nat) (xs : List UInt64) :=
  Effect.life (.alloc p n) :: (stores k p 0 xs ++ [.life (.borrow k p n id)])

variable {s u t : Memory} {k p n id : Nat} {xs : List UInt64}

theorem overwrite (s : Memory) (k : Nat) (c d : Cells) :
    change (change s k c) k d = change s k d := by
  simp only [change,Memory.mk.injEq,true_and]
  funext j
  split <;> simp_all

theorem batch (s : Memory) (c : Cells) (i : Nat) (tail : List Effect)
    (live : s.heap.ledger.cell k = some p) (len : s.heap.extent k = n)
    (free : s.heap.loans k = []) (fit : 8*(i+xs.length) ≤ n) :
    run (change s k c) (stores k p i xs ++ tail) =
      run (change s k (fill c i xs)) tail := by
  induction xs generalizing c i with
  | nil => rfl
  | cons v vs ih =>
    simp only [List.length_cons] at fit
    have step : advance (change s k c) (.write k p i v) =
        some (change s k (put c i v)) := by
      have eq : (change s k c).cells k = c := by simp [change]
      have hp : (change s k c).heap = s.heap := rfl
      simp only [advance,hp,live,len,free,eq,show 8*(i+1) ≤ n by omega,
        and_self,ite_true,overwrite]
    rw [stores,List.cons_append,run,step,Option.bind_some,fill]
    exact ih _ _ (by omega)

theorem refineInit (s : Memory) (p n id : Nat) (xs : List UInt64)
    (fit : 8*xs.length ≤ n) :
    run s (init s.heap.ledger.next p n id xs) = start s p n id xs := by
  cases a : tick s.heap (.alloc p n) with
  | none => simp [init,run,advance,a,start]
  | some h =>
    obtain ⟨_,live,len,free⟩ := create a
    simp only [init,run,advance,a,Option.map_some,Option.bind_some]
    rw [batch (s := {s with heap := h}) _ _ _ live len free (by simpa using fit)]
    cases b : tick h (.borrow s.heap.ledger.next p n id) <;>
      simp [start,a,fit,b,run,advance,change]

theorem overflow (s : Memory) (i : Nat) (tail : List Effect)
    (len : s.heap.extent k = n) (nonempty : xs ≠ []) (large : n < 8*(i+xs.length)) :
    run s (stores k p i xs ++ tail) = none := by
  induction xs generalizing s i with
  | nil => contradiction
  | cons v vs ih =>
    simp only [List.length_cons] at large
    rw [stores,List.cons_append,run]
    simp only [advance]
    split
    · rename_i good
      have bound := good.2.2
      have rest : vs ≠ [] := by
        intro empty
        rw [empty,List.length_nil] at large
        omega
      exact ih _ _ len rest (by omega)
    · rfl

-- Equality includes excess lengths. A successful scalar initialization
-- itself entails the capacity bound.
theorem exactInit (s : Memory) (p n id : Nat) (xs : List UInt64) :
    run s (init s.heap.ledger.next p n id xs) = start s p n id xs := by
  by_cases fit : 8*xs.length ≤ n
  · exact refineInit s p n id xs fit
  cases a : tick s.heap (.alloc p n) with
  | none => simp [init,run,advance,a,start]
  | some h =>
    have len := (create a).2.2.1
    have ne : xs ≠ [] := by intro e; simp [e] at fit
    simp only [init,run,advance,a,Option.map_some,Option.bind_some]
    rw [overflow _ 0 _ len ne (by omega)]
    simp [start,a,fit]

theorem capacity (created : run s (init s.heap.ledger.next p n id xs) = some u) :
    8*xs.length ≤ n := by
  rw [exactInit] at created
  apply Classical.byContradiction
  intro tooBig
  cases a : tick s.heap (.alloc p n) <;> simp [start,a,tooBig] at created

theorem readBack {es : List Effect}
    (created : run s (init s.heap.ledger.next p n id xs) = some u)
    (ok : run u es = some t) (keep : Effect.life (.finish s.heap.ledger.next id) ∉ es)
    (i : Nat) (within : 8*(i+1) ≤ n) :
    let k := s.heap.ledger.next
    fetch t (withAddr ⟨k,p⟩ (p+8*i)) k p n id i = xs[i]? := by
  rw [exactInit] at created
  exact transport created ok keep i within

def blank : Memory := ⟨empty,fun _ _ => some 99⟩
def test (es : List Effect) (k i : Nat) : Option UInt64 := do
  let t ← run blank (init 0 16 24 7 [4,5] ++ es)
  fetch t ⟨k,16+8*i⟩ 0 16 24 7 i

theorem controls :
    test [] 0 1 = some 5 ∧ test [] 0 2 = none ∧ test [] 1 1 = none ∧
    test [.write 0 16 1 9] 0 1 = none ∧ test [.life (.free 0 16 24)] 0 1 = none ∧
    test [.life (.finish 0 7)] 0 1 = none ∧
    (run blank (init 0 16 8 7 [4,5])).isSome = false := by decide +kernel

#print axioms batch
#print axioms refineInit
#print axioms exactInit
#print axioms capacity
#print axioms readBack
#print axioms controls
end Init534
