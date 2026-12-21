import Implementation512
import Captured513

namespace P513
open P510 P511 P511.Futex P512
open NativeRustcVm NativeVm.Transcript

-- Evidence from the actual Rust loop. The check is reduced in the kernel.
abbrev Observation := List UInt64 × List P52.Entry × List P52.Entry
-- Structural insertion sort is transparent to kernel reduction.
-- Its frequency-class stability is proved independently of Rust.
open P52 (Entry freq)
def ins (e : Entry) : List Entry → List Entry
  | [] => [e]
  | a :: xs => if freq e ≤ freq a then e :: a :: xs else a :: ins e xs

def rank : List Entry → List Entry
  | [] => []
  | a :: xs => ins a (rank xs)

theorem permutation (e : Entry) (xs : List Entry) : (ins e xs).Perm (e :: xs) := by
  induction xs with
  | nil => exact .refl _
  | cons a xs ih =>
    rw [ins]
    split
    · exact .refl _
    · exact (ih.cons a).trans (.swap e a xs)

theorem ordered (e : Entry) (xs : List Entry)
    (h : xs.Pairwise (fun a b => freq a ≤ freq b)) :
    (ins e xs).Pairwise (fun a b => freq a ≤ freq b) := by
  induction xs with
  | nil => simp [ins]
  | cons a xs ih =>
    obtain ⟨le, tail⟩ := List.pairwise_cons.mp h
    rw [ins]
    split
    next he =>
      refine List.pairwise_cons.mpr ⟨?_, h⟩
      intro b hb
      rcases List.mem_cons.mp hb with rfl | hb
      · exact he
      · exact Nat.le_trans he (le b hb)
    next he =>
      refine List.pairwise_cons.mpr ⟨?_, ih tail⟩
      intro b hb
      rcases List.mem_cons.mp ((permutation e xs).mem_iff.mp hb) with rfl | hb
      · exact Nat.le_of_lt (Nat.lt_of_not_ge he)
      · exact le b hb

theorem classes (e : Entry) (xs : List Entry) (n : Nat) :
    (ins e xs).filter (fun a => freq a == n) =
    (e :: xs).filter (fun a => freq a == n) := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    rw [ins]
    split
    · rfl
    next he =>
      by_cases eq : freq e = n
      · have ha : freq a ≠ n := by omega
        simp [ih, ha, eq]
      · simp [List.filter_cons, ih, eq]

theorem stable (xs : List Entry) : P52.Stable freq xs (rank xs) := by
  induction xs with
  | nil => exact ⟨.refl _, by simp [rank], fun _ => rfl⟩
  | cons a xs ih =>
    refine ⟨(permutation a (rank xs)).trans (ih.perm.cons a), ordered a _ ih.ordered, ?_⟩
    intro n
    rw [rank, classes]
    simp only [List.filter_cons, ih.ties n]

def accepts (x : Observation) : Bool :=
  let raw := (P51.collect x.1).toList
  decide (x.1.length ≤ 8192) && x.2.1 == raw && x.2.2 == rank raw

theorem equivalent (x : Observation) : accepts x = P511.check x.1 x.2.1 x.2.2 := by
  have eq := P52.stable_unique (stable (P51.collect x.1).toList)
    (P52.reference_stable freq (P51.collect x.1).toList)
  unfold accepts P511.check
  simp only [eq]

def samples : List Observation := [case0, case1, case2, case3, case4, case5, case6, case7, case8, case9, case10, case11, case12, case13, case14, case15, case16, case17, case18, case19]

set_option maxHeartbeats 8000000 in
set_option maxRecDepth 8192 in
theorem checked : samples.all accepts = true := by decide +kernel

theorem observed (x : Observation) (h : x ∈ samples) :
    Contract x.1 x.2.1 x.2.2 :=
  (check_iff _ _ _).mp ((equivalent x).symm.trans ((List.all_eq_true.mp checked) x h))

theorem observed_members (x : Observation) (h : x ∈ samples) :
    x.2.2.map P51.decode = NativeVm.Model.blockMembers x.1 :=
  canonical (observed x h)

-- Per-location logical timestamps. An atomic publication carries a snapshot
-- of the publisher's view. The consumer joins it only on an acquiring read
-- from the release. Location i is the ith initialized program word.
abbrev View := Nat → Nat
structure Message where
  generation : Nat
  front : View
  release : Bool

def receive (v : View) (m : Message) (acq : Bool) : View :=
  fun i => if m.release && acq then max (v i) (m.front i) else v i

structure Versions where
  last : View
  value : Nat → Nat → UInt64

def Read (vs : Versions) (v : View) (i : Nat) (x : UInt64) : Prop :=
  ∃ ts, v i ≤ ts ∧ ts ≤ vs.last i ∧ vs.value i ts = x

theorem visible {v : View} {m : Message} {vs : Versions} {i : Nat} {x : UInt64}
    (hr : m.release = true) (cover : vs.last i ≤ m.front i)
    (r : Read vs (receive v m true) i x) : vs.value i (vs.last i) = x := by
  obtain ⟨ts, lo, hi, val⟩ := r
  have lo' : max (v i) (m.front i) ≤ ts := by simpa [receive, hr] using lo
  have eq := Nat.le_antisymm hi (Nat.le_trans cover (Nat.le_trans (Nat.le_max_right _ _) lo'))
  rw [eq] at val
  exact val

-- A concrete stale witness if either end of the edge is weakened.
def litmus : Versions := ⟨fun _ => 1, fun _ t => if t = 0 then 0 else 73⟩
def packet (r : Bool) : Message := ⟨1, fun _ => 1, r⟩

theorem stale :
    Read litmus (receive (fun _ => 0) (packet true) false) 0 0 ∧
    Read litmus (receive (fun _ => 0) (packet false) true) 0 0 ∧
    ¬ Read litmus (receive (fun _ => 0) (packet true) true) 0 0 := by
  refine ⟨⟨0, by decide, by decide, rfl⟩, ⟨0, by decide, by decide, rfl⟩, ?_⟩
  intro h
  have hz : (73 : UInt64) = 0 := visible (m := packet true) rfl (by decide) h
  contradiction

-- A successful allocation mints the next nonzero identity. A shared
-- loan freezes a generation. Every pointer carries allocation identity.
structure Pointer where
  generation : Nat
  addr : UInt64

structure World where
  mem : Mem 64
  owner : UInt64 → Option Nat
  loans : Nat → Nat
  next : Nat

def writeOK (w : World) (p : Pointer) : Prop :=
  w.owner p.addr = some p.generation ∧ w.loans p.generation = 0

def projectHeap (w : World) : Heap :=
  ⟨w.mem, w.owner, fun p => match w.owner p with
    | none => false
    | some id => decide (w.loans id = 0)⟩

def region (b : Buffer) (p : UInt64) : Prop := ∃ i, i < b.capacity ∧ p = wd b.base i

noncomputable def borrow (w : World) (b : Buffer) (initialized : Mem 64) : World := by
  classical
  exact ⟨initialized, fun p => if region b p then some w.next else w.owner p,
    fun id => if id = w.next then 1 else w.loans id, w.next + 1⟩

structure Fresh (w : World) (b : Buffer) : Prop where
  positive : w.next ≠ 0
  unused : ∀ p, w.owner p ≠ some w.next
  available : ∀ p, region b p → w.owner p = none

theorem owner {w : World} {b : Buffer} {mem : Mem 64} {p : UInt64}
    (h : Fresh w b) : (borrow w b mem).owner p = some w.next ↔ region b p := by
  classical
  by_cases hp : region b p
  · simp [borrow, hp]
  · simp [borrow, hp, h.unused p]

theorem shared {w : World} {b : Buffer} {mem : Mem 64} {p : Pointer}
    (h : Fresh w b) (hp : region b p.addr) : ¬ writeOK (borrow w b mem) p := by
  rintro ⟨ho, hz⟩
  have eq := Option.some.inj (ho.symm.trans ((owner h).mpr hp))
  simp [borrow, eq] at hz

theorem wrong_origin {w : World} {b : Buffer} {mem : Mem 64} {p : Pointer}
    (h : Fresh w b) (hp : region b p.addr) (bad : p.generation ≠ w.next) :
    (borrow w b mem).owner p.addr ≠ some p.generation := by
  intro he
  exact bad (Option.some.inj (he.symm.trans ((owner h).mpr hp)))

-- While shared loans remain live, writes require matching provenance and
-- zero outstanding borrows. Remapping touches only free or unborrowed cells.
inductive Access (a z : World) : Prop where
  | store (ps : UInt64 → Prop) (gen : Nat)
      (permit : ∀ p, ps p → writeOK a ⟨gen,p⟩)
      (outside : ∀ p, ¬ ps p → wordView z.mem p = wordView a.mem p)
      (same : z.owner = a.owner) (counts : z.loans = a.loans)
  | change (ps : UInt64 → Prop)
      (permit : ∀ p id, ps p → a.owner p = some id → a.loans id = 0)
      (outside : ∀ p, ¬ ps p → z.owner p = a.owner p ∧ wordView z.mem p = wordView a.mem p)
      (counts : z.loans = a.loans)

theorem permitted {a z : World} {id : Nat} (loan : a.loans id ≠ 0) (op : Access a z) :
    Effect id (projectHeap a) (projectHeap z) ∧ z.loans id ≠ 0 := by
  cases op with
  | store ps gen permit outside same counts =>
    refine ⟨.write ps ?_ outside same ?_, by rw [counts]; exact loan⟩
    · intro p hp
      have hh : a.owner p = some gen := (permit p hp).1
      have hz : a.loans gen = 0 := (permit p hp).2
      simp [projectHeap, hh, hz]
    · simp [projectHeap, same, counts]
  | change ps permit outside counts =>
    refine ⟨.remap ps ?_ ?_, by rw [counts]; exact loan⟩
    · exact fun p hp ho => loan (permit p id hp ho)
    · intro p hp
      obtain ⟨ho, hm⟩ := outside p hp
      exact ⟨ho, by simp [projectHeap, ho, counts], hm⟩

inductive Steps : World → World → Prop where
  | stop (a : World) : Steps a a
  | next {a m z : World} : Access a m → Steps m z → Steps a z

theorem lift_steps {id : Nat} {a z : World} (loan : a.loans id ≠ 0) (steps : Steps a z) :
    Run id (projectHeap a) (projectHeap z) ∧ z.loans id ≠ 0 := by
  induction steps with
  | stop => exact ⟨.stop _, loan⟩
  | next op _ ih =>
    obtain ⟨e, live⟩ := permitted loan op
    obtain ⟨r, hz⟩ := ih live
    exact ⟨.step e r, hz⟩

-- The message and payload refer to the same generation. The publisher
-- releases its latest writes. The reader may choose any coherent version
-- at or above its acquired view, independently for each location.
structure Publication (w : World) (b : Buffer) (mem : Mem 64) where
  vs : Versions
  prior : View
  msg : Message
  identity : msg.generation = w.next
  release : msg.release = (quoted512.getD 11 0 == 2)
  initialized : ∀ i (hi : i < b.words.length), vs.value i (vs.last i) = b.words[i]
  snapshot : ∀ i, i < b.words.length → msg.front i = vs.last i
  reads : ∀ i, i < b.words.length → ∃ x,
    Read vs (receive prior msg (quoted512.getD 12 0 == 1)) i x ∧ wordView mem (wd b.base i) = some x

theorem acquire {w : World} {b : Buffer} {mem : Mem 64}
    (h : Fresh w b) (pub : Publication w b mem) :
    Sealed b pub.msg.generation (projectHeap (borrow w b mem)) := by
  rw [pub.identity]
  refine ⟨h.positive, ?_, ?_⟩
  · intro i hi
    have ho : (borrow w b mem).owner (wd b.base i) = some w.next :=
      (owner h).mpr ⟨i,hi,rfl⟩
    refine ⟨ho, ?_⟩
    have loan : (borrow w b mem).loans w.next = 1 := by simp [borrow]
    simp [projectHeap, ho, loan]
  · intro i hi
    obtain ⟨x, read, hw⟩ := pub.reads i hi
    have hr : pub.msg.release = true := pub.release
    have he := visible (v := pub.prior) hr (pub.snapshot i hi).symm.le read
    have hx : x = b.words[i] := he.symm.trans (pub.initialized i hi)
    exact hw.trans (congrArg some hx)

theorem composition {M : Type} {g : Guest} {ops : Ops M} {s : Local}
    {past : List Event} {b : Buffer} {w entry z : World} {mem : Mem 64}
    (size : g.code.length ≤ 2^34) (tr : History g ops (.free false) past s)
    (hc : word s = doneCode) (hs : slot s = some b)
    (fresh : Fresh w b) (publication : Publication w b mem)
    (before : Steps (borrow w b mem) entry) (body : Steps entry z)
    (ctx : UInt64) (areas : NativeVm.Entry.Areas) (proof : List UInt8)
    (result : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre entry.mem ctx areas proof result pub)
    (hp : areas.program = b.base) (hl : b.words.length = result.length) :
    result = NativeVm.Model.prepare g.code ∧ Sealed b w.next (projectHeap z) := by
  have initial := acquire fresh publication
  rw [publication.identity] at initial
  have loan : (borrow w b mem).loans w.next ≠ 0 := by simp [borrow]
  obtain ⟨pre, live⟩ := lift_steps loan before
  exact invocation size tr hc hs initial pre (lift_steps live body).1 ctx areas proof result pub he hp hl

#print axioms permutation
#print axioms ordered
#print axioms classes
#print axioms stable
#print axioms equivalent
#print axioms checked
#print axioms observed
#print axioms observed_members
#print axioms visible
#print axioms stale
#print axioms owner
#print axioms shared
#print axioms wrong_origin
#print axioms permitted
#print axioms lift_steps
#print axioms acquire
#print axioms composition
end P513
