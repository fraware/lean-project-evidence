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

theorem extractEpoch {g : Graph} (v : Valid g) : Permitted g := by
  obtain ⟨eq,diff,other,w,r⟩ := shape v
  obtain ⟨ord,_,projs,_⟩ := simulateGraph v
  refine ⟨ord,?_,diff,other,w,r,v.2⟩
  intro u a mem
  rw [projs] at mem
  have inside := (List.mem_filter.mp mem).1
  rw [eq] at inside
  cases h : g.waiter with
  | none =>
    rw [h] at inside
    simp [order] at inside
    rcases inside with pub | claim
    · exact .inr (.inr pub)
    · exact .inl claim
  | some t =>
    rw [h] at inside
    simp [order] at inside
    rcases inside with pub | queue | claim
    · exact .inr (.inr pub)
    · exact .inr (.inl ⟨t,rfl,queue⟩)
    · exact .inl claim

-- A read of 3 uses the initialization. All other reads identify
-- a write in the same word's modification order.
theorem everyRead {g : Graph} (v : Valid g) (u : Nat) (a : Action) (value : Nat)
    (mem : a ∈ g.events u) (read : acquired a = some value) :
    value = 3 ∨ ∃ w ∈ g.mo, w.new = value := by
  have ok := (Bool.and_eq_true_iff.mp (v.2 u)).1
  have enabledAt : ∀ xs, legal g u xs = true → a ∈ xs → ∃ ys, enabled g u ys a = true := by
    intro xs
    induction xs with
    | nil => simp
    | cons b xs ih =>
      rw [legal,Bool.and_eq_true_iff]
      intro h m
      rcases List.mem_cons.mp m with rfl | tail
      · exact ⟨xs,h.2⟩
      · exact ih h.1 tail
  obtain ⟨ys,can⟩ := enabledAt _ ok mem
  have observed : visibleValue g.waiter value = true := by
    cases a with
    | probe n acq | load n acq =>
      cases acq with
      | false => cases read
      | true =>
        have e : n = value := Option.some.inj read
        subst n
        exact (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp can).1).2
    | fail x n acq =>
      cases acq with
      | false => cases read
      | true =>
        have e : n = value := Option.some.inj read
        subst n
        exact (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp can).1).2
    | _ => cases read
  rw [(shape v).1]
  cases h : g.waiter with
  | none =>
    rw [h] at observed
    simp [visibleValue] at observed
    by_cases three : value = 3
    · exact .inl three
    by_cases one : value = 1
    · exact .inr ⟨⟨g.owner,3,1⟩,by simp [order],one.symm⟩
    exact .inr ⟨⟨g.owner,1,0⟩,List.mem_cons_self,show 0 = value by omega⟩
  | some t =>
    rw [h] at observed
    simp [visibleValue] at observed
    by_cases three : value = 3
    · exact .inl three
    by_cases one : value = 1
    · exact .inr ⟨⟨g.owner,3,1⟩,by simp [order],one.symm⟩
    by_cases five : value = 5
    · exact .inr ⟨⟨t,1,5⟩,by simp [order],five.symm⟩
    exact .inr ⟨⟨g.owner,5,0⟩,List.mem_cons_self,show 0 = value by omega⟩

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

-- Every payload write consumes a preceding claim on the same thread.
theorem claimBefore {g : Graph} {u : Nat} {xs : List Action}
    (ok : legal g u xs = true) (m : Action.fill ∈ xs) :
    (⟨u,3,1⟩ : Rmw) ∈ mods u xs := by
  induction xs with
  | nil => simp at m
  | cons a xs ih =>
    rw [legal,Bool.and_eq_true_iff] at ok
    rcases List.mem_cons.mp m with eq | tail
    · subst a
      have prev := ok.2
      cases xs with
      | nil => simp [enabled] at prev
      | cons b ys =>
        simp [enabled] at prev
        subst b
        exact List.mem_cons_self
    · have h := ih ok.1 tail
      cases a <;> simp [mods,h]

theorem singleFill {g : Graph} (v : Valid g) (n : Node)
    (write : atNode g n = some .fill) : n = (g.owner,2) := by
  obtain ⟨u,i⟩ := n
  change (g.events u)[i]? = some .fill at write
  have good := (Bool.and_eq_true_iff.mp (v.2 u)).1
  obtain ⟨eq,diff,_⟩ := shape v
  obtain ⟨_,_,projs,_⟩ := simulateGraph v
  have claim := claimBefore good (List.mem_of_getElem? write)
  rw [projs] at claim
  have inside := (List.mem_filter.mp claim).1
  rw [eq] at inside
  have owner : u = g.owner := by
    cases h : g.waiter <;> rw [h] at inside <;> simpa [order] using inside
  subst u
  obtain ⟨⟨tail,events⟩,_⟩ := endpoints v
  rw [events] at good write
  have rest := (Bool.and_eq_true_iff.mp (Bool.and_eq_true_iff.mp good).1).1
  rw [legal,Bool.and_eq_true_iff] at rest
  have prev := rest.2
  cases tail with
  | nil => simp [enabled] at prev
  | cons b xs =>
    simp [enabled] at prev
    subst b
    have clean := (Bool.and_eq_true_iff.mp rest.1).1
    have empty : mods g.owner xs = [] := by
      have trace := projs g.owner
      rw [events,eq] at trace
      cases h : g.waiter with
      | none =>
        rw [h] at trace
        simpa [mods,thread,order,beforePublish] using trace
      | some t =>
        rw [h] at trace diff
        have ne : t ≠ g.owner := fun e => diff (congrArg some e)
        simpa [mods,thread,order,beforePublish,ne] using trace
    cases i with
    | zero => cases write
    | succ i =>
      cases i with
      | zero => cases write
      | succ i =>
        cases i with
        | zero => rfl
        | succ i =>
          cases i with
          | zero => cases write
          | succ i =>
            change xs[i]? = some .fill at write
            have bad := claimBefore clean (List.mem_of_getElem? write)
            rw [empty] at bad
            contradiction

-- A distinct intervening fill would violate the per-thread claim invariant.
def VisibleFill (g : Graph) :=
  HB g (g.owner,2) (g.reader,0) ∧
  ¬ ∃ n, n ≠ (g.owner,2) ∧ atNode g n = some .fill ∧
    HB g (g.owner,2) n ∧ HB g n (g.reader,0)

theorem visibleFill {g : Graph} (v : Valid g) : VisibleFill g := by
  refine ⟨(sync v).2.2.2,?_⟩
  rintro ⟨n,diff,write,_⟩
  exact diff (singleFill v n write)

theorem graphCaller {b : Buffer} {c : Call} {xs : Writes} {graph : Graph}
    {M : Type} {g : Guest} {ops : Ops M}
    (m : Mem 64) (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (epoch : Permitted graph)
    (bounds : Ranges c b) (safe : Scratch c xs) :
    Published graph ∧ VisibleFill graph ∧
    (∀ s, WriteReadCoherent graph (locations graph) (graph.reader,0) s → s = .payload) ∧
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧
    Sealed b 1 (projectHeap (held b (install (install m (P517.init c b)) xs))) := by
  have v := refineEpoch epoch
  obtain ⟨pub,p,h,read⟩ := readerRun v
  exact ⟨pub,visibleFill v,fun _ => visibility v,caller517 hl hw size h graph.reader read bounds (distinct bounds hl.2.2.2.1)
    (scratchSteps bounds safe)⟩

#print axioms claimBefore
#print axioms singleFill
#print axioms visibleFill
#print axioms extractEpoch
#print axioms everyRead
#print axioms prefixes
#print axioms refineEpoch
#print axioms readerRun
#print axioms visibility
#print axioms graphCaller
end P519
