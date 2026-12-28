import Places526

namespace P526

-- Successful storage operations during one outstanding shared loan.
-- This relation has no end-of-loan operation. Its scope ends at return.
inductive Action (α : Type) where
  | read (p : Place) (value : α)
  | reserveAt (p : Place)
  | moveTo (p : Place)
  | free

variable {α : Type}

def accepted (s : Storage α) (a : Action α) (t : Storage α) : Prop :=
  match a with
  | .read p x => lend s p = some (t,x)
  | .reserveAt p => reserve s p = some t
  | .moveTo p => write s p = some t
  | .free => retire s = some t

inductive Trace : Storage α → List (Action α) → Storage α → Prop where
  | done (s) : Trace s [] s
  | next {s a t as' z} : accepted s a t → Trace t as' z → Trace s (a :: as') z

theorem single {k : Key} {x : α} {a : Action α} {t : Storage α}
    (h : accepted (heldSlot k x) a t) :
    a = .read (slot k) x ∧ t = heldSlot k x := by
  cases a with
  | free => rw [accepted,(retained k x (slot k)).1] at h; contradiction
  | moveTo p => rw [accepted,(retained k x p).2.2.1] at h; contradiction
  | reserveAt p => rw [accepted,(retained k x p).2.1] at h; contradiction
  | read p v =>
    by_cases eq : p = slot k
    · subst p
      rw [accepted,(retained k x (slot k)).2.2.2] at h
      cases h
      exact ⟨rfl,rfl⟩
    · simp [accepted,lend,heldSlot,eq] at h

theorem lifetime {k : Key} {x : α} {as' : List (Action α)} {t : Storage α} :
    Trace (heldSlot k x) as' t ↔
      t = heldSlot k x ∧ ∀ a ∈ as', a = .read (slot k) x := by
  induction as' with
  | nil =>
    constructor
    · intro h
      cases h
      exact ⟨rfl,by simp⟩
    · rintro ⟨rfl,_⟩
      exact .done _
  | cons a rest ih =>
    constructor
    · intro h
      cases h with
      | next h1 h2 =>
        obtain ⟨ea,et⟩ := single h1
        rw [et] at h2
        obtain ⟨last,all⟩ := ih.mp h2
        refine ⟨last,?_⟩
        intro u hu
        rcases List.mem_cons.mp hu with rfl | mem
        · exact ea
        · exact all u mem
    · rintro ⟨last,all⟩
      have ea := all a List.mem_cons_self
      have tail := ih.mpr ⟨last,fun u hu => all u (List.mem_cons_of_mem _ hu)⟩
      refine .next ?_ tail
      rw [ea,accepted]
      exact (retained k x (slot k)).2.2.2

theorem sliceLifetime {d : Bool} {k : Key} {x y : α} {s t : Storage α}
    {as' : List (Action α)} (init : fromSlice d .ok k x = some (s,y))
    (trace : Trace s as' t) :
    y = x ∧ t = heldSlot k x ∧ ∀ a ∈ as', a = .read (slot k) x := by
  rw [delivered] at init
  cases init
  exact ⟨rfl,lifetime.mp trace⟩

#print axioms single
#print axioms lifetime
#print axioms sliceLifetime
end P526
