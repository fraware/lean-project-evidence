import Futex511
import Quoted512
namespace P512
set_option linter.unusedSimpArgs false
open P511 P511.Futex P510
open NativeRustcVm NativeVm.Transcript

-- Vec increment, six futex constants, two pairs of CAS orderings,
-- release swap and fast-path load. Relaxed=0, Acquire=1, Release=2.
theorem source : quoted512 = [1,3,2,1,0,4,3,1,1,0,1,2,1] := by decide

abbrev Cells := List UInt64
def old (x : Option Cells) : Cells :=
  match x with
  | none => []
  | some xs => xs

-- Decompose Vec::push_mut into prefix, initialized tail and length effects.
structure Store (x : Option Cells) (p : UInt64) (ys : Cells) : Prop where
  length : ys.length = (old x).length + quoted512.getD 0 0
  preserved : ys.take (old x).length = old x
  written : ys[(old x).length]? = some p

theorem append {x : Option Cells} {p : UInt64} {ys : Cells} (h : Store x p ys) :
    ys = x.getD [] ++ [p] := by
  have n : ys.length = (old x).length + 1 := h.length
  have ht := h.preserved
  have hw := h.written
  have hs : ys.drop (old x).length = [p] := by
    have hl : (ys.drop (old x).length).length = 1 := by rw [List.length_drop, n]; omega
    have hh : (ys.drop (old x).length).head? = some p := by simpa using hw
    generalize ys.drop (old x).length = zs at hl hh ⊢
    cases zs with
    | nil => simp at hl
    | cons a rest =>
      simp at hl hh
      simp [hl, hh]
  have eq := List.take_append_drop (old x).length ys
  rw [ht, hs] at eq
  cases x <;> exact eq.symm

-- Search returns the abstract slot; insertion/rebalancing preserves other
-- keys. Iterator and sorting semantics are independent premises.
structure Calls (M : Type) where
  empty : M
  add : M → UInt64 → UInt64 → M
  view : M → P51.Groups
  rows : M → List P52.Entry
  sort : List P52.Entry → List P52.Entry
  init : view empty = ∅
  effect : ∀ m k p, k ≠ 0 → ∃ ys, Store ((view m)[k]?) p ys ∧
    view (add m k p) = (view m).insert k ys
  iter : ∀ m, rows m = (view m).toList
  order : ∀ es, P52.Stable P52.freq es (sort es)

variable {M : Type}
def lower (c : Calls M) : Ops M where
  empty := c.empty
  add := c.add
  view := c.view
  enumerate := c.rows
  sort := c.sort
  init := c.init
  append m k p hk := by
    obtain ⟨ys, hs, hv⟩ := c.effect m k p hk
    rw [hv, append hs, Std.TreeMap.getD_eq_getD_getElem?]
  keys := c.iter
  stable := c.order

theorem grouping (c : Calls M) (xs : Cells) (h : xs.length ≤ 8192) :
    Contract xs (collect (lower c) xs) (c.sort (collect (lower c) xs)) :=
  establish (lower c) xs h

-- A successful atomic update checks the old word. CAS retries stutter.
-- Only the private owner may perform either release. No external Once::wait.
def idleCode := quoted512.getD 1 0
def poisonCode := quoted512.getD 2 0
def runningCode := quoted512.getD 3 0
def doneCode := quoted512.getD 4 0
def queuedBit := quoted512.getD 5 0

def win (s : Local) : Bool := word s == idleCode || word s == poisonCode

theorem winner {s : Local} (h : win s = true) : ∃ p, s = .free p := by
  cases s with
  | free p => exact ⟨p, rfl⟩
  | running _ q | allocated _ q _ | written _ q _ => cases q <;> simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h
  | complete _ => simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h

theorem claim {s : Local} (g : Guest) (ops : Ops M) (t : Nat) (h : win s = true) :
    Action g ops s (.beginInit t) (.running t false) ∧
    word (.running t false) = runningCode := by
  obtain ⟨p, rfl⟩ := winner h
  exact ⟨.cas t p, rfl⟩

theorem enqueue {s : Local} (g : Guest) (ops : Ops M) (t : Nat)
    (h : word s = runningCode) :
    ∃ z, Action g ops s (.waitFor t) z ∧ word z = word s + queuedBit ∧ slot z = slot s := by
  cases s with
  | free p => cases p <;> simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h
  | complete _ => simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h
  | running u q =>
    cases q
    · exact ⟨_, .queue u t, rfl, rfl⟩
    · simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h
  | allocated u q b =>
    cases q
    · exact ⟨_, .queueAlloc u t b, rfl, rfl⟩
    · simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h
  | written u q b =>
    cases q
    · exact ⟨_, .queueWritten u t b, rfl, rfl⟩
    · simp [word, win, idleCode, poisonCode, runningCode, quoted512] at h

theorem publish (g : Guest) (ops : Ops M) (t : Nat) (q : Bool) (b : Buffer) :
    History g ops (.allocated t q b) [.waitFor t, .publish t] (.complete b) ∧
    word (.complete b) = doneCode ∧ slot (.complete b) = slot (.written t q b) :=
  ⟨.cons (.write t q b) (.cons (.release t q b) (.nil _)), rfl, rfl⟩

theorem poison (g : Guest) (ops : Ops M) (t u : Nat) (q : Bool) (b : Buffer) :
    Action g ops (.allocated t q b) (.panicInit t) (.free true) ∧
    word (.free true) = poisonCode ∧ Action g ops (.free true) (.beginInit u) (.running u false) :=
  ⟨.unwind t q b, rfl, (claim (s := .free true) g ops u rfl).1⟩

-- A sealed range has allocation identity independently of its address.
structure Heap where
  mem : Mem 64
  owner : UInt64 → Option Nat
  writable : UInt64 → Bool

def Sealed (b : Buffer) (id : Nat) (h : Heap) : Prop :=
  id ≠ 0 ∧ (∀ i, i < b.capacity →
    h.owner (wd b.base i) = some id ∧ h.writable (wd b.base i) = false) ∧
  ∀ i (hi : i < b.words.length), wordView h.mem (wd b.base i) = some b.words[i]

-- A permitted step preserves pinned read-only words. Elsewhere it may
-- allocate, free or write. Word-level framing includes overlapping writes.
def Frame (id : Nat) (a z : Heap) : Prop :=
  ∀ p, a.owner p = some id → a.writable p = false →
    z.owner p = some id ∧ z.writable p = false ∧ wordView z.mem p = wordView a.mem p

-- Footprints contain all affected word windows, including partially
-- overlapping stores. Mapping changes require authority over the old owner.
inductive Effect (id : Nat) (a z : Heap) : Prop where
  | write (touched : UInt64 → Prop)
      (permit : ∀ p, touched p → a.writable p = true)
      (same : ∀ p, ¬ touched p → wordView z.mem p = wordView a.mem p)
      (owners : z.owner = a.owner) (permissions : z.writable = a.writable)
  | remap (touched : UInt64 → Prop)
      (lease : ∀ p, touched p → a.owner p ≠ some id)
      (outside : ∀ p, ¬ touched p → z.owner p = a.owner p ∧
        z.writable p = a.writable p ∧ wordView z.mem p = wordView a.mem p)

theorem frame {id : Nat} {a z : Heap} (e : Effect id a z) : Frame id a z := by
  intro p ho hw
  cases e with
  | write touched permit same owners permissions =>
    have hn : ¬ touched p := by
      intro h
      have clash := permit p h
      rw [hw] at clash
      contradiction
    exact ⟨by rw [owners, ho], by rw [permissions, hw], same p hn⟩
  | remap touched lease outside =>
    obtain ⟨ha, hp, hm⟩ := outside p (fun h => lease p h ho)
    exact ⟨ha.trans ho, hp.trans hw, hm⟩

inductive Run (id : Nat) : Heap → Heap → Prop where
  | stop (h : Heap) : Run id h h
  | step {a m z : Heap} : Effect id a m → Run id m z → Run id a z

variable {b : Buffer} {id : Nat} {a z : Heap}

theorem protect (len : b.words.length ≤ b.capacity) (h : Sealed b id a)
    (r : Run id a z) : Sealed b id z := by
  induction r with
  | stop => exact h
  | step e _ ih =>
    have f := frame e
    apply ih
    refine ⟨h.1, ?_, ?_⟩
    · intro i hi
      obtain ⟨ho, hw⟩ := h.2.1 i hi
      exact ⟨(f _ ho hw).1, (f _ ho hw).2.1⟩
    · intro i hi
      obtain ⟨ho, hw⟩ := h.2.1 i (Nat.lt_of_lt_of_le hi len)
      exact (f _ ho hw).2.2.trans (h.2.2 i hi)

theorem unique_generation {other : Nat} (cap : 0 < b.capacity)
    (len : b.words.length ≤ b.capacity) (h : Sealed b id a)
    (r : Run id a z) (observed : z.owner (wd b.base 0) = some other) : other = id :=
  Option.some.inj (observed.symm.trans (((protect len h r).2.1 0 cap).1))

theorem invocation {g : Guest} {ops : Ops M} {s : Local} {past : List Event}
    (size : g.code.length ≤ 2^34) (tr : History g ops (.free false) past s)
    (hc : word s = doneCode) (hs : slot s = some b)
    {entry : Heap} (hseal : Sealed b id a) (before : Run id a entry) (body : Run id entry z)
    (ctx : UInt64) (areas : NativeVm.Entry.Areas) (proof : List UInt8)
    (observed : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre entry.mem ctx areas proof observed pub)
    (hp : areas.program = b.base) (hl : b.words.length = observed.length) :
    observed = NativeVm.Model.prepare g.code ∧ Sealed b id z := by
  have hv := (retention size tr hc hs (.nil _)).1
  have len := hv.1.2.2.2.1
  have hm := protect len hseal before
  exact ⟨P510.entry g b size hv entry.mem ctx areas proof observed pub he hp hl hm.2.2,
    protect len hm body⟩

-- Sampled states of the two-thread forced-poison run. Intermediate local
-- phases are annotations. The executable supplies only their atomic words.
inductive Samples (g : Guest) (o : Ops M) : Local → List Nat → Local → Prop where
  | endAt (s : Local) : Samples g o s [word s] s
  | next {s m z : Local} {e : Event} {ws : List Nat} :
      Action g o s e m → Samples g o m ws z → Samples g o s (word s :: ws) z

theorem history {g : Guest} {o : Ops M} {s z : Local} {ws : List Nat}
    (h : Samples g o s ws z) : ∃ es, History g o s es z := by
  induction h with
  | endAt s => exact ⟨[], .nil s⟩
  | next a _ ih =>
    obtain ⟨es, tr⟩ := ih
    exact ⟨_, .cons a tr⟩

theorem replay (g : Guest) (o : Ops M) (first last : Buffer)
    (lf : Layout g first) (wf : first.words = P511.prepare o g.code)
    (ll : Layout g last) (wl : last.words = P511.prepare o g.code) :
    Samples g o (.free false) observed512 (.complete last) := by
  have run : Samples g o (.free false) [3,1,1,2,1,1,5,5,0,0] (.complete last) := by
    refine .next (.cas 0 false) ?_
    refine .next (.alloc 0 false first lf wf) ?_
    refine .next (.unwind 0 false first) ?_
    refine .next (.cas 1 true) ?_
    refine .next (.alloc 1 false last ll wl) ?_
    refine .next (.queueAlloc 1 2 last) ?_
    refine .next (.write 1 true last) ?_
    refine .next (.release 1 true last) ?_
    exact .next (.acquire 2 (.complete last) last rfl rfl) (.endAt _)
  exact run

#print axioms history
#print axioms replay

#print axioms source
#print axioms append
#print axioms grouping
#print axioms winner
#print axioms claim
#print axioms enqueue
#print axioms publish
#print axioms poison
#print axioms frame
#print axioms unique_generation
#print axioms protect
#print axioms invocation
end P512
