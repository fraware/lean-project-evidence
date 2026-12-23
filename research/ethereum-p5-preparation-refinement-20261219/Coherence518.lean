import Caller517
namespace P518
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517

-- Successful RMWs only, in modification order, newest first.
-- The local phase is computed from this thread's most recent modification.
def pending (u : Nat) : List Rmw → Bool
  | [] => false
  | a :: xs => if a.tid = u then a.new == 1 else pending u xs

def current : List Rmw → Nat
  | [] => 3
  | a :: _ => a.new

-- Projection of the call path without exclusive reset or separate wait().
-- The old value condition is the predecessor-read requirement for an RMW.
def admissible (a : Rmw) (xs : List Rmw) : Prop :=
  a.old = current xs ∧
  ((pending a.tid xs = false ∧
    (((a.old = 3 ∨ a.old = 2) ∧ a.new = 1) ∨ (a.old = 1 ∧ a.new = 5))) ∨
   (pending a.tid xs = true ∧ (a.new = 2 ∨ a.new = 0)))

def valid : List Rmw → Prop
  | [] => True
  | a :: xs => valid xs ∧ admissible a xs

def SyncPC (xs : List Rmw) (p : Threads) :=
  ∀ t, p t = .holding ↔ pending t xs = true

def Clean (p : Threads) := ∀ t, p t ≠ .initialized

theorem extend {xs : List Rmw} {p : Threads} {t y : Nat} {q : PC}
    (h : SyncPC xs p) (c : Clean p) (n : q ≠ .initialized)
    (e : q = .holding ↔ y = 1) (old : Nat) :
    SyncPC (⟨t,old,y⟩ :: xs) (setPC p t q) ∧ Clean (setPC p t q) := by
  constructor
  · intro u
    by_cases eq : u = t
    · subst u
      simpa [pending,setPC] using e
    · simpa [pending,setPC,eq,Ne.symm eq] using h u
  · intro u
    by_cases eq : u = t
    · simpa [setPC,eq] using n
    · simpa [setPC,eq] using c u

private theorem shadow (p : Threads) (u : Nat) (a b : PC) :
    setPC (setPC p u a) u b = setPC p u b := by
  funext t
  by_cases h : t = u <;> simp [setPC,h]

theorem derive {xs : List Rmw} (h : valid xs) :
    ∃ p, Runs xs.reverse (current xs) p ∧ SyncPC xs p ∧ Clean p := by
  induction xs with
  | nil => exact ⟨_, .start, by simp [SyncPC,pending], by simp [Clean]⟩
  | cons a xs ih =>
    obtain ⟨u,x,y⟩ := a
    change valid xs ∧ admissible ⟨u,x,y⟩ xs at h
    obtain ⟨p,hp,hs,hc⟩ := ih h.1
    have src : current xs = 3 ∨ ∃ a ∈ xs.reverse, a.new = current xs := by
      cases xs with
      | nil => exact .inl rfl
      | cons a rest => exact .inr ⟨a,by simp,rfl⟩
    obtain ⟨prev,branch⟩ := h.2
    change x = current xs at prev
    subst x
    rw [List.reverse_cons]
    rcases branch with ⟨free,op⟩ | ⟨held,out⟩
    · have can : ¬ owns (p u) := by
        rintro (own|ready)
        · have bad := (hs u).mp own
          change pending u xs = false at free
          rw [free] at bad
          contradiction
        · exact hc u ready
      have read := Runs.read u _ hp can src
      rcases op with ⟨eligible,win⟩ | ⟨busy,queue⟩
      · change y = 1 at win
        subst y
        exact ⟨_,.claim u read (by simp [setPC]) eligible,by rw [shadow]; exact extend (t := u) (q := .holding) (y := 1) hs hc (by decide) (by simp) _⟩
      · change y = 5 at queue
        change current xs = 1 at busy
        subst y
        rw [busy] at read ⊢
        exact ⟨_,.mark u read (by simp [setPC]),by rw [shadow]; exact extend (t := u) (q := .polling) (y := 5) hs hc (by decide) (by simp) _⟩
    · have owner := (hs u).mpr held
      change y = 2 ∨ y = 0 at out
      rcases out with rfl | rfl
      · exact ⟨_,.panic u hp owner,extend (t := u) (q := .polling) (y := 2) hs hc (by decide) (by simp) _⟩
      · exact ⟨_,.publish u (.fill u hp owner) (by simp [setPC]),by rw [shadow]; exact extend (t := u) (q := .returned) (y := 0) hs hc (by decide) (by simp) _⟩

theorem completed_read {xs : List Rmw} (h : valid xs)
    (rf : ∃ a ∈ xs, a.new = 0) (u : Nat) :
    ∃ p, Runs xs.reverse (current xs) p ∧ p u = .loaded 0 := by
  obtain ⟨p,run,_,_⟩ := derive h
  obtain ⟨ts,ex,hm⟩ := simulate run
  obtain ⟨o,chain,ht⟩ := exclusion ex
  obtain ⟨a,ha,zero⟩ := rf
  have mem : a ∈ xs.reverse := List.mem_reverse.mpr ha
  have found : a ∈ xs.reverse.filter (fun v => v.new == 0) :=
    List.mem_filter.mpr ⟨mem,by simp [zero]⟩
  rcases unique_source chain with ⟨_,rfl,_⟩ | ⟨_,empty⟩
  · have free : ¬ owns (p u) := by
      rw [hm u,ht]
      simp
    exact ⟨_,.read u 0 run free (.inr ⟨a,mem,zero⟩),by simp [setPC]⟩
  · rw [empty] at found
    contradiction

#print axioms extend
#print axioms derive
#print axioms completed_read
end P518
