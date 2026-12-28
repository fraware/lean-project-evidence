import Std
namespace Lease531

-- Project one generation and the two synchronous calls. Never reuse a ticket.
structure Key where
  ticket : Nat
  base : Nat
  size : Nat
  deriving DecidableEq, Repr

inductive Phase where
  | fresh | active | done
  deriving DecidableEq, Repr

inductive Life where
  | absent
  | live (key : Key) (reader owner : Phase)
  | freed
  deriving DecidableEq, Repr

abbrev Event := Key × Nat

def step : Life → Event → Option Life
  | .absent, (k,0) =>
      if k.ticket > 0 ∧ k.base > 0 ∧ k.base % 8 = 0 ∧ k.size > 0 ∧
        k.size % 8 = 0 ∧ k.base + k.size ≤ 2^64 then
        some (.live k .fresh .fresh) else none
  | .live k r w, (q,n) =>
      if k = q then
        match n,r,w with
        | 1,.fresh,_ => some (.live k .active w)
        | 2,.active,_ => some (.live k .done w)
        | 3,_,.fresh => some (.live k r .active)
        | 4,_,.active => some (.live k r .done)
        | 5,.done,.done => some .freed
        | _,_,_ => none
      else none
  | _,_ => none

def run (s : Life) : List Event → Option Life
  | [] => some s
  | e::es => (step s e).bind fun z => run z es

theorem free (s : Life) (k : Key) :
    step s (k,5) = some .freed ↔ s = .live k .done .done := by
  cases s with
  | live q r w => cases r <;> cases w <;> simp [step]
  | _ => simp [step]

def held (k : Key) (reader : Bool) : Life → Prop
  | .live q r w => q = k ∧ (if reader then r else w) = .active
  | _ => False

theorem retain {s t : Life} {e : Event} {k : Key} {reader : Bool}
    (h : held k reader s) (ok : step s e = some t)
    (keep : e.2 ≠ (if reader then 2 else 4)) : held k reader t := by
  obtain ⟨q,n⟩ := e
  cases s with
  | absent | freed => contradiction
  | live a r w =>
    simp only [held] at h
    obtain ⟨rfl,h⟩ := h
    simp only [step] at ok
    split at ok
    · split at ok <;> cases reader <;> simp_all [held] <;> subst t <;> exact ⟨rfl,rfl⟩
    · contradiction

theorem continuous {es : List Event} {s t : Life} {k : Key} {reader : Bool}
    (h : held k reader s) (ok : run s es = some t)
    (keep : ∀ e ∈ es, e.2 ≠ (if reader then 2 else 4)) : held k reader t := by
  induction es generalizing s with
  | nil => simp [run] at ok; exact ok ▸ h
  | cons e es ih =>
    cases st : step s e with
    | none => simp [run,st] at ok
    | some z =>
      exact ih (retain h st (keep e (by simp))) (by simpa [run,st] using ok)
        (fun a ha => keep a (by simp [ha]))

def sample : Key := ⟨1,4096,8⟩
theorem controls :
    let k := sample
    let s := Life.live k .active .done
    step s (k,5) = none ∧
    step s ({k with ticket := 2},2) = none ∧
    step s ({k with base := 8192},2) = none ∧
    step s ({k with size := 16},2) = none ∧
    run s [(k,2),(k,2)] = none ∧
    run s [(k,2),(k,5)] = some .freed := by decide +kernel

#print axioms free
#print axioms retain
#print axioms continuous
#print axioms controls
end Lease531
