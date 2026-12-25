import Generated523
namespace P523
open P520 P522
set_option maxRecDepth 8192
set_option maxHeartbeats 8000000

-- A failed CAS and a post-wait reload cannot both occur within one
-- iteration. Their response field is shared. Unused inputs are harmless.
def iteration (d : Bool) (x y m p : Nat) (won : Bool) : Option Segment :=
  (if d then debugMir else fastMir) x y m p won

def casesFor (d : Bool) : List (Option Edge) :=
  (words.flatMap fun a => words.flatMap fun b => words.map fun c =>
    some ⟨6,entry d a b c⟩) ++
  (words.flatMap fun x => words.flatMap fun y =>
    [0,1,2].flatMap fun m => [1,5].flatMap fun p =>
    [true,false].map fun won =>
      (iteration d x y m p won).map (fun s => ⟨x,s⟩))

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
  | probe {rs} : Reach d 6 rs → Reach d 6 (readWord 2 :: rs)

theorem enterLoop {d : Bool} {rs : List Row} (h : Reach d 6 rs)
    {a b c : Nat} (ha : a ∈ words) (hb : b ∈ words) (hc : c ∈ words) :
    Reach d (entry d a b c).dest ((entry d a b c).rows.reverse ++ rs) := by
  apply Reach.take (e := ⟨6,entry d a b c⟩) h
  exact List.mem_append.mpr (.inl (List.mem_flatMap.mpr ⟨a,ha,List.mem_flatMap.mpr
    ⟨b,hb,List.mem_map.mpr ⟨c,hc,rfl⟩⟩⟩))

-- Each external response at the MIR header extends every matching
-- reachable prefix. No fuel or upper bound on the number of back edges.
theorem iterateLoop {d : Bool} {rs : List Row} {x y m p : Nat}
    (h : Reach d x rs) (hx : x ∈ words) (hy : y ∈ words)
    (hm : m ∈ [0,1,2]) (hp : p ∈ [1,5]) (won : Bool) :
    ∃ s, iteration d x y m p won = some s ∧
      Reach d s.dest (s.rows.reverse ++ rs) ∧ exitOK s = true := by
  have hw : won ∈ [true,false] := by cases won <;> simp
  have mem : (iteration d x y m p won).map (fun s => Edge.mk x s) ∈ casesFor d :=
    List.mem_append.mpr (.inr (List.mem_flatMap.mpr ⟨x,hx,List.mem_flatMap.mpr
      ⟨y,hy,List.mem_flatMap.mpr ⟨m,hm,List.mem_flatMap.mpr
        ⟨p,hp,List.mem_map.mpr ⟨won,hw,rfl⟩⟩⟩⟩⟩))
  cases e : iteration d x y m p won with
  | none => rw [e] at mem; exact False.elim (total d mem)
  | some s =>
    rw [e] at mem
    exact ⟨s,rfl,.take (e := ⟨x,s⟩) h mem,(segment d ⟨x,s⟩ mem).1⟩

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
  | probe _ ih => rw [run,ih]; rfl

-- The MIR controller only sees local fields. A history supplies its
-- own occurrence labels and thread identities.
def normalize (r : Row) : Row :=
  ⟨r.op,1,0,r.seen,r.expected,r.dst,if change r then 1 else 0,r.ord,r.fail⟩

def stampOK (r : Row) : Prop :=
  r.id = if change r then r.src + 1 else 0

theorem restore {d : Bool} (rs : List Row) (ids : ∀ r ∈ rs, stampOK r) :
    run d (rs.map normalize) = run d rs := by
  induction rs with
  | nil => rfl
  | cons r rs ih =>
    have id := ids r List.mem_cons_self
    have old := ih (fun a h => ids a (List.mem_cons_of_mem _ h))
    have step (q : PC) : next d q (normalize r) = next d q r := by
      cases r
      rfl
    have good : wellFormed (normalize r) = wellFormed r := by
      have flags : change (normalize r) = change r := rfl
      have tags : atomicRow (normalize r) = atomicRow r := rfl
      have table : allows (normalize r) = allows r := rfl
      unfold stampOK at id
      unfold wellFormed
      rw [flags,tags,table]
      simp only [normalize,id]
      cases change r <;> simp
    simp only [List.map_cons,run,old,good,step]

theorem stopEarly {d : Bool} {rs extra : List Row} {q : PC}
    (h : run d (extra ++ rs) = some q) : ∃ p, run d rs = some p := by
  induction extra generalizing q with
  | nil => exact ⟨q,h⟩
  | cons r extra ih =>
    cases e : run d (extra ++ rs) with
    | none => simp [run,e] at h
    | some p => exact ih e

def FromCuts (d : Bool) (rs : List Row) : Prop :=
  ∀ t, ∃ s extra, Reach d s (extra ++ (view t rs).map normalize)

theorem localSimulation {d : Bool} {rs : List Row} (paths : FromCuts d rs)
    (ids : ∀ r ∈ rs, stampOK r) (t : Nat) :
    ∃ p, Steps d (view t rs) p := by
  obtain ⟨s,xs,h⟩ := paths t
  obtain ⟨q,ok⟩ := stopEarly (exactRun.mpr (simulation h))
  rw [restore (view t rs) (fun r hr => ids r (List.mem_filter.mp hr).1)] at ok
  exact ⟨q,exactRun.mp ok⟩

theorem interleave {d : Bool} {rs : List Row}
    (all : ∀ t, ∃ q, Steps d (view t rs) q) : control d rs = true := by
  induction rs with
  | nil => rfl
  | cons r rs ih =>
    rw [P522.control,Bool.and_eq_true_iff]
    constructor
    · apply ih
      intro t
      obtain ⟨q,h⟩ := all t
      by_cases e : r.tid = t
      · have path : Steps d (r :: view t rs) q := by simpa [view,e] using h
        cases path with
        | step old _ _ => exact ⟨_,old⟩
      · exact ⟨q,by simpa [view,e] using h⟩
    · obtain ⟨q,h⟩ := all r.tid
      rw [exactRun.mpr h]
      rfl

theorem controlFromCuts {d : Bool} {rs : List Row} (paths : FromCuts d rs)
    (ids : ∀ r ∈ rs, stampOK r) : control d rs = true :=
  interleave (localSimulation paths ids)

theorem publicationFromCuts {d : Bool} {rs : List Row} (paths : FromCuts d rs)
    (ids : ∀ r ∈ rs, stampOK r) :
    P521.protocol (graph rs) = true ∧ P521.noReset (graph rs) = true :=
  laws (controlFromCuts paths ids)

def start3 : Edge := ⟨6,⟨3,[mark 6, readWord 3, readWord 3, readWord 3]⟩⟩
def lost : Edge := ⟨3,⟨3,[row 1 3 3 1 1 1]⟩⟩
def start2 : Edge := ⟨6,⟨2,[mark 6,readWord 2,readWord 2,readWord 2]⟩⟩
def abortEdge (unwinding : Bool) : Edge :=
  ⟨2,⟨if unwinding then 12 else 11,
    [row 2 2 2 1 1 1,row (if unwinding then 7 else 3) 1 0 2 2 0]⟩⟩

theorem witnesses (d : Bool) :
    some start3 ∈ casesFor d ∧ some lost ∈ casesFor d ∧
    some (abortEdge true) ∈ casesFor d ∧ some (abortEdge false) ∈ casesFor d := by
  cases d <;> decide +kernel

theorem retryEntry (d : Bool) : some start2 ∈ casesFor d := by
  cases d <;> decide +kernel

theorem arbitraryLosses (d : Bool) (n : Nat) :
    ∃ rs, Reach d 3 rs ∧ rs.length = n + 4 := by
  induction n with
  | zero => exact ⟨_,.take (e := start3) .initial (witnesses d).1,rfl⟩
  | succ n ih =>
    obtain ⟨rs,h,len⟩ := ih
    refine ⟨_,.take (e := lost) h (witnesses d).2.1,?_⟩
    rw [List.length_append,List.length_reverse,len]
    change 1 + (n + 4) = _
    omega

-- After a prior poison, any finite mixed sequence of returned errors and caught unwinds.
def attempts (xs : List Bool) : List Row :=
  xs.flatMap fun p => (abortEdge p).body.rows.reverse ++ start2.body.rows.reverse

theorem mixedRetries (d : Bool) (xs : List Bool) : Reach d 6 (attempts xs) := by
  induction xs with
  | nil => exact .initial
  | cons p xs ih =>
    have inside := Reach.take (e := start2) ih (retryEntry d)
    change Reach d 6 (((abortEdge p).body.rows.reverse ++ start2.body.rows.reverse) ++ attempts xs)
    rw [List.append_assoc]
    cases p with
    | true => exact .caught (.take (e := abortEdge true) inside (witnesses d).2.2.1)
    | false => exact .retry (.take (e := abortEdge false) inside (witnesses d).2.2.2)

-- A check on the coarse PC alone would miss this substitution.
theorem distinctExits (d : Bool) :
    pc 11 = pc 12 ∧
    advance d (pc 2) (abortEdge true).body.rows = some (pc 11) ∧
    exitOK ⟨11,(abortEdge true).body.rows⟩ = false ∧
    exitOK ⟨12,(abortEdge false).body.rows⟩ = false := by
  cases d <;> decide +kernel

def agree (d : Bool) : Bool :=
  let expected := if d then debugObserved else fastObserved
  let got := (casesFor d).filterMap id
  got.all (fun e => expected.contains e) && expected.all (fun e => got.contains e)

#eval if agree false && agree true then "PASS 523 exact sets" else "MISMATCH"
end P523
#print axioms P523.certificate
#print axioms P523.total
#print axioms P523.segment
#print axioms P523.enterLoop
#print axioms P523.iterateLoop
#print axioms P523.appendRun
#print axioms P523.simulation
#print axioms P523.restore
#print axioms P523.stopEarly
#print axioms P523.localSimulation
#print axioms P523.interleave
#print axioms P523.controlFromCuts
#print axioms P523.publicationFromCuts
#print axioms P523.witnesses
#print axioms P523.retryEntry
#print axioms P523.arbitraryLosses
#print axioms P523.mixedRetries
#print axioms P523.distinctExits
