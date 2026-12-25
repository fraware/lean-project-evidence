import Generated523
namespace P523
open P520 P522
set_option maxRecDepth 8192
set_option maxHeartbeats 8000000

-- A failed CAS and a post-wait reload cannot both occur within one
-- iteration. Their response field is shared. Unused inputs are harmless.
def casesFor (d : Bool) : List (Option Edge) := Id.run do
  let mut out : List (Option Edge) := []
  for a in words do
    for b in words do
      for c in words do
        out := some ⟨6,entry d a b c⟩ :: out
  for word in words do
    for reply in words do
      for mode in [0,1,2] do
        for prior in [1,5] do
          for won in [true,false] do
            let f := if d then debugMir else fastMir
            out := ((f word reply mode prior won).map (fun s => ⟨word,s⟩)) :: out
  return out

def checked (d : Bool) (x : Option Edge) :=
  match x with
  | none => false
  | some e => good d e

theorem certificate (d : Bool) : (casesFor d).all (checked d) = true := by
  cases d <;> decide +kernel

theorem total (d : Bool) : none ∉ casesFor d := by
  intro h
  have bad := List.all_eq_true.mp (certificate d) none h
  cases bad

theorem segment (d : Bool) (e : Edge) (h : some e ∈ casesFor d) :
    exitOK e.body = true ∧
    advance d (pc e.origin) e.body.rows = some (pc e.body.dest) := by
  have ok := List.all_eq_true.mp (certificate d) (some e) h
  simp only [checked,good,Bool.and_eq_true_iff,beq_iff_eq] at ok
  exact ⟨ok.1.2,ok.2⟩

-- A finite derivation may go around any back edge any number of
-- times. Restart after error and after a caught unwind are separate
-- environment actions. No restart from a successful return.
inductive Reach (d : Bool) : Nat → List Row → Prop where
  | initial : Reach d 6 []
  | take {e : Edge} {rs} : Reach d e.origin rs → some e ∈ casesFor d →
      Reach d e.body.dest (e.body.rows.reverse ++ rs)
  | retry {rs} : Reach d 11 rs → Reach d 6 rs
  | caught {rs} : Reach d 12 rs → Reach d 6 rs

theorem appendRun {d : Bool} {rs : List Row} {q : PC} (h : run d rs = some q)
    (xs : List Row) : run d (xs.reverse ++ rs) = advance d q xs := by
  induction xs generalizing q rs with
  | nil => simpa [advance] using h
  | cons r xs ih =>
    rw [List.reverse_cons,List.append_assoc,List.singleton_append]
    by_cases ok : wellFormed r = true
    · cases e : next d q r with
      | some p =>
        have step : run d (r :: rs) = some p := by simp [run,h,ok,e]
        simpa [advance,ok,e] using ih step
      | none =>
        have bad : run d (r :: rs) = none := by simp [run,h,ok,e]
        have stuck (ys : List Row) : run d (ys ++ r :: rs) = none := by
          induction ys with
          | nil => exact bad
          | cons a ys old => simp [run,old]
        simp [stuck,advance,ok,e]
    · have bad : run d (r :: rs) = none := by simp [run,h,ok]
      have stuck (ys : List Row) : run d (ys ++ r :: rs) = none := by
        induction ys with
        | nil => exact bad
        | cons a ys old => simp [run,old]
      simp [stuck,advance,ok]

theorem simulation {d : Bool} {s : Nat} {rs : List Row} (h : Reach d s rs) :
    Steps d rs (pc s) := by
  apply exactRun.mp
  induction h with
  | initial => rfl
  | @take e rs _ mem ih =>
    rw [appendRun ih]
    exact (segment d e mem).2
  | retry _ ih => exact ih
  | caught _ ih => exact ih

def agree (d : Bool) : Bool :=
  let expected := if d then debugObserved else fastObserved
  let got := (casesFor d).filterMap id
  got.all (fun e => expected.contains e) && expected.all (fun e => got.contains e)

#eval if agree false && agree true then "PASS 523 exact sets" else "MISMATCH"
end P523
#print axioms P523.certificate
#print axioms P523.total
#print axioms P523.segment
#print axioms P523.appendRun
#print axioms P523.simulation
