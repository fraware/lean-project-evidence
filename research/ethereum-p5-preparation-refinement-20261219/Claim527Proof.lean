import Publication527
namespace P527
open P520 P522
set_option maxHeartbeats 4000000

-- A slot write must immediately follow successful ownership acquisition
-- in its thread, even if other threads intervene in the global list.
def Claimed (rs : List Row) (f : Fill) : Prop :=
  ∃ newer r older cas tail, rs = newer ++ r :: older ∧
    older.length = f.tick ∧ r.op = 4 ∧ r.tid = f.tid ∧
    view f.tid older = cas :: tail ∧ cas.tid = f.tid ∧ cas.op = 2 ∧ cas.dst = 1

theorem toOwner {d : Bool} {r : Row} {pc : PC}
    (h : next d pc r = some .owner) : r.op = 2 ∧ r.dst = 1 := by
  unfold next at h
  split at h <;> simp [resumeAt] at h <;>
    (repeat' split at h) <;> simp_all

theorem filledBy {d : Bool} {r : Row} {rs : List Row}
    (h : control d (r :: rs) = true) (fill : r.op = 4) :
    ∃ cas tail, view r.tid rs = cas :: tail ∧ cas.tid = r.tid ∧ cas.op = 2 ∧ cas.dst = 1 := by
  obtain ⟨q,hq⟩ := perThread h r.tid
  have path : Steps d (r :: view r.tid rs) q := by simpa [view] using hq
  have owner : Steps d (view r.tid rs) .owner := by
    cases path with
    | @step _ _ pc _ prev _ n =>
      cases pc <;> simp [next,fill] at n
      exact prev
  generalize e : view r.tid rs = xs at owner
  cases owner with
  | @step a rest _ _ _ _ n =>
    have mem : a ∈ view r.tid rs := by rw [e]; exact List.mem_cons_self
    exact ⟨a,rest,rfl,beq_iff_eq.mp (List.mem_filter.mp mem).2,toOwner n⟩

theorem occurrence {d : Bool} {rs : List Row} {f : Fill}
    (h : control d rs = true) (mem : f ∈ marks rs) : Claimed rs f := by
  induction rs with
  | nil => cases mem
  | cons r rs ih =>
    have tail := ih (Bool.and_eq_true_iff.mp h).1
    have extend (inside : f ∈ marks rs) : Claimed (r :: rs) f := by
      obtain ⟨ys,s,z,a,b,eq,rest⟩ := tail inside
      exact ⟨r :: ys,s,z,a,b,by rw [eq]; rfl,rest⟩
    rw [marks] at mem
    split at mem
    · rename_i wrote
      rcases List.mem_cons.mp mem with eq | inside
      · subst f
        obtain ⟨a,b,ok⟩ := filledBy h wrote
        exact ⟨[],r,rs,a,b,rfl,rfl,wrote,rfl,ok⟩
      · exact extend inside
    · exact extend mem

theorem winning {d : Bool} {u : Row} {rs : List Row} (h : check d u rs = true) :
    ∃ k w a, Link u rs k w a ∧ Claimed (u :: rs) ⟨k,w.tid⟩ := by
  obtain ⟨k,w,a,link⟩ := P527.derive h
  simp only [check,Bool.and_eq_true_iff] at h
  exact ⟨k,w,a,link,occurrence h.1.1.1.1 (by rw [link.one]; exact List.mem_cons_self)⟩

#print axioms toOwner
#print axioms filledBy
#print axioms occurrence
#print axioms winning
end P527
