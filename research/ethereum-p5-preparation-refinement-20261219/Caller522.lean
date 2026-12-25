import Thread522
import Caller520
namespace P522
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518 P520

-- Rows are ordered by modification order for writes only. A read's
-- source is checked in the graph, never against the latest prefix.
def ordered : List Row → Bool
  | [] => true
  | r :: rs => ordered rs &&
    (if change r then r.src == (mo rs).length && r.seen == current (mo rs) &&
      (runThread (thread r.tid (mo (r :: rs)))).isSome else true)

theorem orderSound {rs : List Row} (h : ordered rs = true) :
    predecessor (mo rs) ∧ LocalOK (mo rs) := by
  induction rs with
  | nil => exact ⟨trivial,fun _ => by simp [mo,thread,runThread]⟩
  | cons r rs ih =>
    rw [ordered,Bool.and_eq_true_iff] at h
    obtain ⟨ord,ctrl⟩ := ih h.1
    by_cases w : change r = true
    · have step := h.2
      rw [ite_eq_left w,Bool.and_eq_true_iff,Bool.and_eq_true_iff] at step
      constructor
      · rw [mo,ite_eq_left w]
        exact ⟨ord,beq_iff_eq.mp step.1.2⟩
      intro t
      by_cases eq : r.tid = t
      · subst t
        obtain ⟨q,hq⟩ := Option.isSome_iff_exists.mp step.2
        rw [hq]
        simp
      · rw [mo,ite_eq_left w]
        simpa [thread,P520.update,eq] using ctrl t
    · rw [mo,ite_eq_right w]
      exact ⟨ord,ctrl⟩

theorem writerInMO {rs : List Row} {w : P521.Event} (mem : w ∈ graph rs)
    (write : w.writes = true) : ∃ a ∈ mo rs, a.new = w.dst ∧ a.tid = w.tid := by
  induction rs with
  | nil => cases mem
  | cons r rs ih =>
    have extend (p : w ∈ graph rs) : ∃ a ∈ mo (r :: rs), a.new = w.dst ∧ a.tid = w.tid := by
      obtain ⟨a,ha,rest⟩ := ih p
      refine ⟨a,?_,rest⟩
      rw [mo]
      split
      · exact List.mem_cons_of_mem _ ha
      · exact ha
    rw [graph] at mem
    split at mem
    · rcases List.mem_cons.mp mem with e|tail
      · subst w
        change P520.change r = true at write
        rw [mo,ite_eq_left write]
        exact ⟨update r,List.mem_cons_self,rfl,rfl⟩
      · exact extend tail
    · exact extend mem

-- The certificate checks the selected release and the slot seal against
-- the raw trace. No reads-from, synchronization, or latest-read input.
abbrev Checked (d : Bool) (u a : Row) (rs : List Row) (w : P521.Event) :=
  control d (u :: a :: rs) = true ∧ P521.valid (graph (u :: a :: rs)) = true ∧
  ordered (u :: a :: rs) = true ∧ linear (u :: a :: rs) = true ∧
  u.op = 5 ∧ a.op = 0 ∧ a.seen = 0 ∧ u.tid = a.tid ∧
  w ∈ graph (u :: a :: rs) ∧ w.writes = true ∧ w.dst = 0 ∧
  phase (a :: rs) = .sealedBy w.tid (P521.finish w)

abbrev Linked (u a : Row) (rs : List Row) (w : P521.Event) :=
  P521.rf w (event rs.length a) ∧
  P521.HB (graph (u :: a :: rs)) w (event rs.length a) ∧
  fills (u :: a :: rs) = [w.tid] ∧ u.src = P521.finish w ∧ u.tid = a.tid

variable {u a : Row} {rs : List Row} {d : Bool} {w : P521.Event}

theorem handoff (ok : Checked d u a rs w) : Linked u a rs w := by
  obtain ⟨path,v,_,lin,useOp,load,zero,same,hw,ww,zw,hseal⟩ := ok
  have ha : event rs.length a ∈ graph (u :: a :: rs) := by
    simp [graph,atomicRow,P520.change,useOp,load]
  obtain ⟨p,n⟩ := laws path
  obtain ⟨z,hz,r,z0,_,hb,_⟩ := P521.publication v p ha zero
  have e := Nat.le_antisymm (P521.finalWrite v n hw ww zw hz r.1)
    (P521.finalWrite v n hz r.1 z0 hw ww)
  have both : P521.rf w (event rs.length a) :=
    ⟨ww,e.symm.trans r.2.1,zw.trans zero.symm⟩
  have eq := P521.uniqueRF v hz hw r both
  subst z
  obtain ⟨t,ph,fill⟩ := singleOwner lin useOp
  rw [hseal] at ph
  simp only [P520.Phase.sealedBy.injEq] at ph
  rw [← ph.1] at fill
  exact ⟨both,hb,fill,ph.2.symm,same⟩

theorem weakCaller {b : Buffer} {c : Call} {xs : Writes}
    {M : Type} {g : Guest} {ops : Ops M} {old gen : Nat} (m : Mem 64)
    (ok : Checked d u a rs w) (fresh : old < gen)
    (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (bounds : Ranges c b) (safe : Scratch c xs) :
    Linked u a rs w ∧ Protected old gen b (install m (P517.init c b)) ∧
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧
    Sealed b 1 (projectHeap (held b (install (install m (P517.init c b)) xs))) := by
  have link := handoff ok
  obtain ⟨_,_,ord,_,_,_,_,_,mem,wr,z,_⟩ := ok
  obtain ⟨a',ha,eq,_⟩ := writerInMO mem wr
  obtain ⟨pre,ctrl⟩ := orderSound ord
  obtain ⟨p,execution,read⟩ := completed_read (projectMO pre ctrl).1
    ⟨a',ha,eq.trans z⟩ u.tid
  exact ⟨link,protectedLoan fresh b _,caller517 hl hw size execution u.tid read bounds
    (distinct bounds hl.2.2.2.1) (scratchSteps bounds safe)⟩

end P522
#print axioms P522.orderSound
#print axioms P522.writerInMO
#print axioms P522.handoff
#print axioms P522.weakCaller
