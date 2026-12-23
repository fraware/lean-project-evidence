import Projection518
import Table520
namespace P520
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518

-- A serialized observer record. Source 0 denotes the initial state.
-- Rows and the projected modifications are stored newest first.
structure Row where
  op : Nat
  tid : Nat
  src : Nat
  seen : Nat
  expected : Nat
  dst : Nat
  id : Nat
  ord : Nat
  fail : Nat
  deriving DecidableEq

def change (r : Row) := r.op == 2 || r.op == 3 || r.op == 7
def update (r : Row) : Rmw := ⟨r.tid,r.seen,r.dst⟩
def mo : List Row → List Rmw
  | [] => []
  | r :: rs => if change r then update r :: mo rs else mo rs

def ids : List Row → List Nat
  | [] => []
  | r :: rs => if change r then r.id :: ids rs else ids rs

def lastFor (u : Nat) (rs : List Row) := rs.find? (fun r => r.tid == u)
def previous (u : Nat) (rs : List Row) (p : Row → Bool) :=
  ((lastFor u rs).map p).getD false

-- The table is emitted by executing the pinned futex call and Drop paths.
def allows (r : Row) : Bool :=
  rules520.contains [r.op,if r.op == 1 then r.expected else r.seen,r.dst,r.ord,r.fail]

def guardOK (r : Row) (xs : List Rmw) : Bool :=
  if r.op == 2 then !pending r.tid xs else pending r.tid xs

def claimAt (r : Row) := r.op == 2 && r.dst == 1
def reads (r : Row) := r.op == 0 || r.op == 1

def branch (r : Row) (rs : List Row) : Bool :=
  let actor := previous r.tid rs
  let held := pending r.tid (mo rs)
  match r.op with
  | 0 => !held && allows r
  | 1 | 2 => !held && allows r && actor (fun x => reads x && x.seen == r.expected) &&
      (r.op == 1 || r.expected == r.seen)
  | 3 | 7 => held && allows r &&
      (if r.dst == 0 then actor (fun x => x.op == 4) else actor claimAt)
  | 4 => held && actor claimAt
  | 5 => current (mo rs) == 0 && actor (fun x =>
      (reads x && x.seen == 0) || (x.op == 3 && x.dst == 0))
  | 6 => !held
  | _ => false

def checkRow (r : Row) (rs : List Row) : Bool :=
  let xs := mo rs
  r.src == xs.length &&
  (if change r then r.id == r.src + 1 && r.seen == current xs &&
      allows r && guardOK r xs
   else r.id == 0 && (!reads r || r.seen == current xs)) &&
  branch r rs

def accepts : List Row → Bool
  | [] => true
  | r :: rs => accepts rs && checkRow r rs

theorem stamp {r : Row} {rs : List Row} (h : accepts (r :: rs) = true) :
    r.src = (mo rs).length := by
  simp only [accepts,checkRow,Bool.and_eq_true_iff,beq_iff_eq] at h
  exact h.2.1.1

theorem writeLaw {r : Row} {rs : List Row} (h : accepts (r :: rs) = true)
    (w : change r = true) :
    r.id = (mo rs).length + 1 ∧ admissible (update r) (mo rs) := by
  have source := stamp h
  simp only [accepts,checkRow,w,ite_true,Bool.and_eq_true_iff,beq_iff_eq] at h
  obtain ⟨⟨⟨num,old⟩,tab⟩,guard⟩ := h.2.1.2
  refine ⟨num.trans (congrArg (fun n => n+1) source),old,?_⟩
  simp only [change,Bool.or_eq_true,beq_iff_eq] at w
  unfold update
  rcases w with (cas|release)|panic
  · simp [guardOK,cas] at guard
    simp [allows,rules520,cas] at tab
    refine .inl ⟨guard,?_⟩
    change ((r.seen = 3 ∨ r.seen = 2) ∧ r.dst = 1) ∨ (r.seen = 1 ∧ r.dst = 5)
    omega
  · simp [guardOK,release] at guard
    simp [allows,rules520,release] at tab
    refine .inr ⟨guard,?_⟩
    change r.dst = 2 ∨ r.dst = 0
    omega
  · simp [guardOK,panic] at guard
    simp [allows,rules520,panic] at tab
    refine .inr ⟨guard,?_⟩
    change r.dst = 2 ∨ r.dst = 0
    omega

theorem projection {rs : List Row} (h : accepts rs = true) :
    valid (mo rs) ∧ ids rs = (List.range' 1 (mo rs).length).reverse := by
  induction rs with
  | nil => exact ⟨trivial,rfl⟩
  | cons r rs ih =>
    have prev := (Bool.and_eq_true_iff.mp h).1
    obtain ⟨ok,eq⟩ := ih prev
    by_cases w : change r = true
    · obtain ⟨id,step⟩ := writeLaw h w
      rw [mo,ids,ite_eq_left w,ite_eq_left w]
      refine ⟨⟨ok,step⟩,?_⟩
      have z (n : Nat) : List.range' 1 (n+1) = List.range' 1 n ++ List.range' (1+n) 1 := by
        rw [List.range'_append_1]
      rw [List.length_cons,z,List.reverse_append,eq,id]
      rw [Nat.add_comm (mo rs).length 1]
      rfl
    · simpa only [mo,ids,ite_eq_right w] using And.intro ok eq

theorem fresh {rs : List Row} (h : accepts rs = true) : (ids rs).Nodup := by
  rw [(projection h).2,List.nodup_reverse]
  exact List.nodup_range' 1

-- The ordinal is stable under every later extension of the history.
def sourceAt (k : Nat) : List Rmw → Option Nat
  | [] => if k = 0 then some 3 else none
  | a :: xs => if k = xs.length+1 then some a.new else sourceAt k xs

theorem located {r : Row} {rs : List Row} (h : accepts (r :: rs) = true)
    (acq : reads r = true) :
    sourceAt r.src (mo rs) = some r.seen := by
  have s := stamp h
  have nc : change r = false := by
    simp [reads] at acq
    rcases acq with a | a <;> simp [change,a]
  have ok := (Bool.and_eq_true_iff.mp h).2
  simp [checkRow,nc,acq] at ok
  have seen : r.seen = current (mo rs) := by tauto
  rw [s,seen]
  cases mo rs <;> simp [current,sourceAt]

theorem stable {k : Nat} {xs : List Rmw} (le : k ≤ xs.length) (ys : List Rmw) :
    sourceAt k (ys ++ xs) = sourceAt k xs := by
  induction ys with
  | nil => rfl
  | cons a ys ih =>
    have ne : k ≠ (ys ++ xs).length + 1 := by rw [List.length_append]; omega
    rw [List.cons_append,sourceAt,ite_eq_right ne,ih]

theorem uniquePublication {rs : List Row} (h : accepts rs = true)
    (done : current (mo rs) = 0) :
    ∃ w, (mo rs).reverse.getLast? = some w ∧
      (mo rs).reverse.filter (fun a => a.new == 0) = [w] := by
  obtain ⟨p,run,_⟩ := derive (projection h).1
  obtain ⟨ts,ex,_⟩ := simulate run
  obtain ⟨o,chain,_⟩ := exclusion ex
  rcases unique_source chain with ⟨_,_,result⟩ | ⟨bad,_⟩
  · exact result
  · exact False.elim (bad done)

-- The final fast-path reader is selected by the trace, not supplied as
-- an observation. Marker 5 denotes entry to a synchronous shared borrow.
def terminal (u a : Row) (rs : List Row) : Bool :=
  accepts (u :: a :: rs) && u.op == 5 && a.op == 0 && a.tid == u.tid

theorem observed {u a : Row} {rs : List Row} (h : terminal u a rs = true) :
    a.seen = 0 ∧ a.ord = 1 ∧ a.src = (mo rs).length ∧
    ∃ p, Runs (mo rs).reverse (current (mo rs)) p ∧ p u.tid = .loaded 0 := by
  simp only [terminal,Bool.and_eq_true_iff,beq_iff_eq] at h
  obtain ⟨⟨⟨ok,useOp⟩,load⟩,_⟩ := h
  have prev := (Bool.and_eq_true_iff.mp ok).1
  have useOK := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp ok).2).2
  have readOK := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp prev).2).2
  have done : current (mo rs) = 0 := by
    simpa [mo,change,load] using (Bool.and_eq_true_iff.mp
      (show (current (mo (a :: rs)) == 0 && previous u.tid (a :: rs) (fun x =>
        (reads x && x.seen == 0) || (x.op == 3 && x.dst == 0))) = true by
        simpa [branch,useOp] using useOK)).1
  have ord : a.ord = 1 := by
    simp [branch,load,allows,rules520] at readOK
    omega
  have src := stamp prev
  have seen := located prev (by simp [reads,load])
  have zero : a.seen = 0 := by
    rw [src] at seen
    cases e : mo rs <;> rw [e] at seen done <;> simp [current,sourceAt] at seen done
    omega
  refine ⟨zero,ord,src,?_⟩
  have validHistory := (projection (Bool.and_eq_true_iff.mp prev).1).1
  apply completed_read validHistory
  cases e : mo rs with
  | nil => rw [e] at done; cases done
  | cons b bs => rw [e] at done; exact ⟨b,List.mem_cons_self,done⟩

#print axioms stamp
#print axioms writeLaw
#print axioms projection
#print axioms fresh
#print axioms located
#print axioms stable
#print axioms uniquePublication
#print axioms observed
end P520
