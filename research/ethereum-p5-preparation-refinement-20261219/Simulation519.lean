import Graph519
namespace P519
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518

-- The role check constrains individual successful operations, without
-- assuming their global order, presence, counts or absence of duplicates.
def role (w : Nat) (q : Option Nat) (a : Rmw) : Prop :=
  a = ⟨w,3,1⟩ ∨ (∃ t, q = some t ∧ a = ⟨t,1,5⟩) ∨
    a = ⟨w,beforePublish q,0⟩

def Permitted (g : Graph) : Prop :=
  predecessor g.mo ∧
  (∀ u, ∀ a ∈ mods u (g.events u), role g.owner g.waiter a) ∧
  g.waiter ≠ some g.owner ∧ g.reader ≠ g.owner ∧
  (g.events g.owner).head? = some .useData ∧
  (g.events g.reader).head? = some .useData ∧
  ∀ u, aligned g u = true

theorem prefixes (w : Nat) (q : Option Nat) (xs : List Rmw)
    (ord : predecessor xs) (ops : ∀ a ∈ xs, role w q a) :
    xs = [] ∨ xs = [⟨w,3,1⟩] ∨
    (∃ t, q = some t ∧ xs = [⟨t,1,5⟩,⟨w,3,1⟩]) ∨ xs = order w q := by
  induction xs with
  | nil => exact .inl rfl
  | cons a xs ih =>
    change predecessor xs ∧ a.old = current xs at ord
    have e := ord.2
    have smaller := ih ord.1 (fun b hb => ops b (List.mem_cons_of_mem _ hb))
    rcases ops a List.mem_cons_self with rfl | ⟨t,rfl,rfl⟩ | rfl
    · rcases smaller with rfl | rfl | ⟨t,rfl,rfl⟩ | rfl
      · exact .inr (.inl rfl)
      · cases e
      · cases e
      · cases q <;> cases e
    · rcases smaller with rfl | rfl | ⟨s,_,rfl⟩ | rfl
      · cases e
      · exact .inr (.inr (.inl ⟨t,rfl,rfl⟩))
      · cases e
      · cases e
    · rcases smaller with rfl | rfl | ⟨s,rfl,rfl⟩ | rfl
      · cases q <;> cases e
      · cases q with
        | none => exact .inr (.inr (.inr rfl))
        | some => cases e
      · exact .inr (.inr (.inr rfl))
      · cases q <;> cases e

theorem refineEpoch {g : Graph} (p : Permitted g) : Valid g := by
  obtain ⟨ord,roles,diff,other,w,r,threads⟩ := p
  have ops : ∀ a ∈ g.mo, role g.owner g.waiter a := by
    intro a ha
    apply roles a.tid
    have same := threads a.tid
    simp [aligned] at same
    rw [same.2]
    exact List.mem_filter.mpr ⟨ha,by simp⟩
  have published : (⟨g.owner,beforePublish g.waiter,0⟩ : Rmw) ∈ g.mo := by
    have h := threads g.owner
    simp [aligned] at h
    suffices m : (⟨g.owner,beforePublish g.waiter,0⟩ : Rmw) ∈ thread g.owner g.mo from
      (List.mem_filter.mp m).1
    rw [← h.2]
    have ok := h.1
    cases a : g.events g.owner with
    | nil => simp [a] at w
    | cons act xs =>
      simp [a] at w
      subst act
      rw [a,legal] at ok
      have pub := (Bool.and_eq_true_iff.mp ok).2
      cases xs with
      | nil => simp [enabled] at pub
      | cons e rest =>
        simp [enabled] at pub
        subst e
        exact List.mem_cons_self
  have eq : g.mo = order g.owner g.waiter := by
    rcases prefixes g.owner g.waiter g.mo ord ops with z | z | ⟨t,_,z⟩ | z
    · simp [z] at published
    · simp [z] at published
    · simp [z] at published
    · exact z
  refine ⟨?_,threads⟩
  simp [boundary,eq,diff,other,w,r]

-- The terminal acquire supplies the P5.18 observation and its source.
theorem readerRun {g : Graph} (v : Valid g) :
    Published g ∧ ∃ p, Runs g.mo.reverse (current g.mo) p ∧ p g.reader = .loaded 0 := by
  have pub := sync v
  obtain ⟨old,e,src,_,_,_⟩ := pub.2.2.1
  obtain ⟨ord,localOK,_⟩ := simulateGraph v
  have rf : ReadsFrom g.mo ⟨g.reader,0,0⟩ := ⟨_,src,rfl⟩
  exact ⟨pub,(actualSource ord localOK rf rfl).2⟩

-- A single payload write following zero initialization. Under atomic
-- write-read coherence a load that happens after this write cannot
-- read the earlier initial value. No assumption on the loaded bits.
inductive Source where
  | initial | payload

-- Index zero is the initial write. Index one is the sole payload write.
-- A general lower bound on reads-from, specialized only at the use site.
def serial : Source → Nat
  | .initial => 0
  | .payload => 1

def WriteReadCoherent (g : Graph) (write : Source → Option Node)
    (read : Node) (source : Source) :=
  ∀ w n, write w = some n → HB g n read → serial w ≤ serial source

def locations (g : Graph) : Source → Option Node
  | .initial => none
  | .payload => some (g.owner,2)

theorem visibility {g : Graph} {s : Source} (v : Valid g)
    (coh : WriteReadCoherent g (locations g) (g.reader,0) s) :
    s = .payload := by
  have bound := coh .payload _ rfl (sync v).2.2.2
  cases s with
  | initial => exact False.elim ((by decide : ¬ (1 : Nat) ≤ 0) bound)
  | payload => rfl

theorem graphCaller {b : Buffer} {c : Call} {xs : Writes} {graph : Graph}
    {M : Type} {g : Guest} {ops : Ops M}
    (m : Mem 64) (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (v : Valid graph)
    (bounds : Ranges c b) (safe : Scratch c xs) :
    Published graph ∧
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧
    Sealed b 1 (projectHeap (held b (install (install m (P517.init c b)) xs))) := by
  obtain ⟨pub,p,h,read⟩ := readerRun v
  exact ⟨pub,caller517 hl hw size h graph.reader read bounds (distinct bounds hl.2.2.2.1)
    (scratchSteps bounds safe)⟩

#print axioms prefixes
#print axioms refineEpoch
#print axioms readerRun
#print axioms visibility
#print axioms graphCaller
end P519
