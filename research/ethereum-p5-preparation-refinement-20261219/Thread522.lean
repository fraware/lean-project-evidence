import Retry520
import Graph521
namespace P522
open P520 P521

-- Newest first, as in P520. A marker retains its place in the local
-- execution, even though it contributes no atomic event to the graph.
inductive PC where
  | idle | fast | force | enter | compare (old : Nat)
  | park | blocked | reload | owner | filled | wake (ok : Bool)
  | ready | checked
  deriving DecidableEq

def resumeAt (v : Nat) : PC :=
  if v = 0 then .ready else if v = 5 then .park else .compare v

def next (debug : Bool) (pc : PC) (r : Row) : Option PC :=
  match pc, r.op with
  | .idle, 6 => some .fast
  | .idle, 0 => if r.seen != 0 then some .idle else none
  | .fast, 0 => some (if r.seen == 0 then .ready else .force)
  | .force, 0 => some (if r.seen == 0 then .ready else .enter)
  | .enter, 0 | .reload, 0 => some (resumeAt r.seen)
  | .compare old, 1 => if old == r.expected then some (resumeAt r.seen) else none
  | .compare old, 2 => if old == r.expected && old == r.seen then
      some (if r.dst == 1 then .owner else .park) else none
  | .park, 8 => some .blocked
  | .blocked, 9 => some .reload
  | .owner, 4 => some .filled
  | .owner, 7 | .owner, 3 => if r.dst == 2 then
      some (if r.seen == 5 then .wake false else .idle) else none
  | .filled, 3 => if r.dst == 0 then
      some (if r.seen == 5 then .wake true else .ready) else none
  | .wake ok, 10 => some (if ok then .ready else .idle)
  | .ready, 0 => if debug && r.seen == 0 then some .checked else none
  | .ready, 5 => if debug then none else some .idle
  | .checked, 5 => some .idle
  | _, _ => none

def atomicRow (r : Row) := r.op == 0 || r.op == 1 || change r

def wellFormed (r : Row) : Bool :=
  if atomicRow r then allows r &&
    (if change r then r.id == r.src + 1 else r.id == 0)
  else r.id == 0 && r.seen == 0 && r.expected == 0 &&
    r.dst == 0 && r.ord == 0 && r.fail == 0

def run (debug : Bool) : List Row → Option PC
  | [] => some .idle
  | r :: rs => do
    let pc ← run debug rs
    if wellFormed r then next debug pc r else none

def view (t : Nat) (rs : List Row) := rs.filter fun r => r.tid == t

def control (debug : Bool) : List Row → Bool
  | [] => true
  | r :: rs => control debug rs && (run debug (view r.tid (r :: rs))).isSome

inductive Steps (debug : Bool) : List Row → PC → Prop where
  | start : Steps debug [] .idle
  | step {r rs pc out} : Steps debug rs pc → wellFormed r = true →
      next debug pc r = some out → Steps debug (r :: rs) out

variable {d : Bool} {rs : List Row} {pc : PC}

theorem exactRun : run d rs = some pc ↔ Steps d rs pc := by
  constructor
  · intro h
    induction rs generalizing pc with
    | nil =>
      simp [run] at h
      subst pc
      exact .start
    | cons r rs ih =>
      cases e : run d rs with
      | none => simp [run,e] at h
      | some q =>
        by_cases ok : wellFormed r = true
        · exact .step (ih e) ok (by simpa [run,e,ok] using h)
        · simp [run,e,ok] at h
  · intro h
    induction h with
    | start => rfl
    | step _ ok out ih => simp [run,ih,ok,out]

theorem perThread (ok : control d rs = true) (t : Nat) :
    ∃ q, Steps d (view t rs) q := by
  induction rs with
  | nil => exact ⟨_,.start⟩
  | cons r rs ih =>
    rw [control,Bool.and_eq_true_iff] at ok
    by_cases h : r.tid = t
    · subst t
      obtain ⟨q,hq⟩ := Option.isSome_iff_exists.mp ok.2
      exact ⟨q,exactRun.mp hq⟩
    · simpa [view,h] using ih ok.1

def event (i : Nat) (r : Row) : Event :=
  ⟨i,r.tid,r.src,change r,(if r.op == 1 then r.fail else r.ord) == 1,
    r.ord == 2,r.seen,r.dst⟩

def graph : List Row → List Event
  | [] => []
  | r :: rs => if atomicRow r then event rs.length r :: graph rs else graph rs

theorem rowLaw (r : Row) (i : Nat) (h : allows r = true) :
    protocol [event i r] = true ∧ noReset [event i r] = true := by
  by_cases f : r.op = 1
  · simp [allows,rules520,f] at h
    simp [event,change,protocol,noReset,f]
    omega
  · simp [allows,rules520,f] at h
    simp [event,change,protocol,noReset,f]
    omega

theorem laws (ok : control d rs = true) :
    protocol (graph rs) = true ∧ noReset (graph rs) = true := by
  induction rs with
  | nil => exact ⟨rfl,rfl⟩
  | cons r rs ih =>
    obtain ⟨q,hq⟩ := perThread ok r.tid
    have path : Steps d (r :: view r.tid rs) q := by simpa [view] using hq
    have good : wellFormed r = true := by cases path with | step _ h _ => exact h
    have prev := ih (Bool.and_eq_true_iff.mp ok).1
    by_cases a : atomicRow r = true
    · rw [wellFormed,ite_eq_left a] at good
      have head := rowLaw r rs.length (Bool.and_eq_true_iff.mp good).1
      simp only [graph,a,ite_true,protocol,noReset,List.all_cons,List.all_nil,
        Bool.and_eq_true_iff] at head prev ⊢
      exact ⟨⟨head.1.1,prev.1⟩,head.2.1,prev.2⟩
    · simpa only [graph,ite_eq_right a] using prev

theorem common (ok : control d rs = true) (v : valid (graph rs) = true)
    {x y : Event} (hx : x ∈ graph rs) (hy : y ∈ graph rs)
    (a : x.seen = 0) (b : y.seen = 0) :
    x.src = y.src ∧ ∃ w ∈ graph rs, rf w x ∧ rf w y ∧
      HB (graph rs) w x ∧ HB (graph rs) w y :=
  samePublication v (laws ok).2 (laws ok).1 hx hy a b

end P522
#print axioms P522.exactRun
#print axioms P522.perThread
#print axioms P522.rowLaw
#print axioms P522.laws
#print axioms P522.common
