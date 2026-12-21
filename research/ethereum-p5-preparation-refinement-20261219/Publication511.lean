import Composition510

namespace P511
open P52 (Entry freq Stable)
open NativeVm.Model

/-- Raw entries are defined by the input, independently of any map implementation.
    Post-sort entries preserve every payload, frequency order and ascending ties. -/
structure Contract (xs : List UInt64) (raw sorted : List Entry) : Prop where
  bound : xs.length ≤ 8192
  exactRows : raw = P51.entries xs
  permutation : sorted.Perm raw
  increasing : sorted.Pairwise (fun a b => freq a ≤ freq b)
  ties : ∀ n : Nat, (sorted.filter (fun e => freq e == n)).Pairwise
    (fun a b => a.1 < b.1)

/-- Successful operations only. The view relates a collection to its ordered contents. -/
structure Ops (M : Type) where
  empty : M
  add : M → UInt64 → UInt64 → M
  enumerate : M → List Entry
  sort : List Entry → List Entry
  view : M → P51.Groups
  init : view empty = ∅
  append : ∀ m k v, k ≠ 0 →
    view (add m k v) = (view m).insert k ((view m).getD k [] ++ [v])
  keys : ∀ m, enumerate m = (view m).toList
  stable : ∀ es, Stable freq es (sort es)

variable {M : Type}

def push (ops : Ops M) (m : M) (r : P51.Row) :=
  if r.1 = 0 then m else ops.add m r.1 r.2.toUInt64

def collect (ops : Ops M) (xs : List UInt64) :=
  ops.enumerate (xs.zipIdx.foldl (push ops) ops.empty)

theorem fold_view (ops : Ops M) (ps : List P51.Row) (m : M) :
    ops.view (ps.foldl (push ops) m) = ps.foldl P51.push (ops.view m) := by
  induction ps generalizing m with
  | nil => rfl
  | cons p ps ih =>
    rw [List.foldl_cons, List.foldl_cons, ih]
    by_cases h : p.1 = 0
    · simp [push, P51.push, h]
    · simp [push, P51.push, h, ops.append _ _ _ h]

theorem collection (ops : Ops M) (xs : List UInt64) :
    collect ops xs = (P51.collect xs).toList := by
  rw [collect, ops.keys, fold_view, ops.init]
  rfl

theorem establish (ops : Ops M) (xs : List UInt64) (h : xs.length ≤ 8192) :
    Contract xs (collect ops xs) (ops.sort (collect ops xs)) := by
  rw [collection]
  have hs := ops.stable (P51.collect xs).toList
  exact ⟨h, P51.grouping xs, hs.perm, hs.ordered, P52.ascending_ties xs _ hs⟩

theorem consume {xs : List UInt64} {raw ys : List Entry} (h : Contract xs raw ys) :
    Stable freq (P51.collect xs).toList ys := by
  apply P52.stable_of_order xs ys _ h.increasing h.ties
  rw [P51.grouping, ← h.exactRows]
  exact h.permutation

theorem canonical {xs : List UInt64} {raw ys : List Entry} (h : Contract xs raw ys) :
    ys.map P51.decode = blockMembers xs :=
  P52.block_eq xs h.bound ys (consume h)

theorem recover {xs : List UInt64} {raw ys : List Entry} (h : Contract xs raw ys)
    (e : Entry) (he : e ∈ ys) :
    P53.decode e.2.length.toUInt64.toNat (P53.encode e.2) = e.2 :=
  P53.entry_roundtrip xs h.bound ys (consume h) e he

theorem independent {xs : List UInt64} {r s ys zs : List Entry}
    (h : Contract xs r ys) (k : Contract xs s zs) : r = s ∧ ys = zs :=
  ⟨h.exactRows.trans k.exactRows.symm, P52.stable_unique (consume h) (consume k)⟩

def emit (ops : Ops M) (xs : List UInt64) :=
  let es := ops.sort (collect ops xs)
  es.length.toUInt64 :: es.flatMap P53.emit

def prepare (ops : Ops M) (xs : List UInt64) :=
  (fiatShamirIv xs.toArray).toList ++ xs.length.toUInt64 ::
    (P53.slices 8191 xs).flatMap (emit ops)

theorem all_blocks (ops : Ops M) (xs : List UInt64) :
    prepare ops xs = NativeVm.Model.prepare xs := by
  have he : emit ops = P53.block ops.sort := by
    funext b
    unfold emit
    rw [collection]
    rfl
  rw [prepare, he]
  exact P53.prepare_eq ops.sort ops.stable xs

-- A witness to the operation laws, using Lean's ordered map.
def reference : Ops P51.Groups where
  empty := ∅
  add m k v := m.insert k (m.getD k [] ++ [v])
  enumerate m := m.toList
  sort es := es.mergeSort (fun a b => decide (freq a ≤ freq b))
  view m := m
  init := rfl
  append _ _ _ _ := rfl
  keys _ := rfl
  stable := P52.reference_stable freq

theorem realized (xs : List UInt64) (h : xs.length ≤ 8192) :
    ∃ raw ys, Contract xs raw ys :=
  ⟨_, _, establish reference xs h⟩

open P510 (Guest Buffer Valid Layout)

/-- One static root, a private candidate and a published allocation.
    Threads interleave at these abstract events. Failed construction returns to idle. -/
inductive State where
  | idle
  | building (tid : Nat)
  | owned (tid : Nat) (candidate : Buffer)
  | ready (value : Buffer)

inductive Event where
  | beginInit (tid : Nat)
  | allocate (tid : Nat)
  | panicInit (tid : Nat)
  | publish (tid : Nat)
  | waitFor (tid : Nat)
  | read (tid : Nat) (value : Buffer)
  | reject (tid : Nat)

inductive Step (g : Guest) (ops : Ops M) : State → Event → State → Prop where
  | start (t : Nat) : Step g ops .idle (.beginInit t) (.building t)
  | allocate (t : Nat) (b : Buffer) (hl : Layout g b)
      (hw : b.words = prepare ops g.code) :
      Step g ops (.building t) (.allocate t) (.owned t b)
  | abort (t : Nat) : Step g ops (.building t) (.panicInit t) .idle
  | drop (t : Nat) (b : Buffer) : Step g ops (.owned t b) (.panicInit t) .idle
  | publish (t : Nat) (b : Buffer) :
      Step g ops (.owned t b) (.publish t) (.ready b)
  | waitFor (t : Nat) (s : State) : Step g ops s (.waitFor t) s
  | read (t : Nat) (b : Buffer) : Step g ops (.ready b) (.read t b) (.ready b)
  | reject (t : Nat) (s : State) : Step g ops s (.reject t) s

inductive Trace (g : Guest) (ops : Ops M) : State → List Event → State → Prop where
  | nil (s : State) : Trace g ops s [] s
  | cons {s m z : State} {e : Event} {es : List Event} :
      Step g ops s e m → Trace g ops m es z → Trace g ops s (e :: es) z

def Safe (g : Guest) : State → Prop
  | .idle | .building _ => True
  | .owned _ b | .ready b => Valid g b

def root : State → Option Buffer
  | .ready b => some b
  | _ => none

variable {g : Guest} {ops : Ops M} {s z : State} {e : Event} {es : List Event}

theorem preservation (hsize : g.code.length ≤ 2^34) (hs : Safe g s)
    (step : Step g ops s e z) : Safe g z := by
  cases step with
  | allocate t b hl hw =>
    exact ⟨hl, (P58.execution _ _ hsize).mpr (hw.trans (all_blocks ops g.code))⟩
  | start | abort | drop => trivial
  | _ => exact hs

theorem trace_safe (hsize : g.code.length ≤ 2^34) (hs : Safe g s)
    (tr : Trace g ops s es z) : Safe g z := by
  induction tr with
  | nil => exact hs
  | cons h _ ih => exact ih (preservation hsize hs h)

-- Once a reader can acquire the reference, every future state still owns
-- the same buffer, including its object, base, capacity and every word.
theorem pinned {b : Buffer} (h : root s = some b)
    (step : Step g ops s e z) : root z = some b ∧ ∀ t, e ≠ .publish t := by
  cases step <;> simp_all [root]

theorem lifetime {b : Buffer} (h : root s = some b) (tr : Trace g ops s es z) :
    root z = some b ∧ ∀ t, Event.publish t ∉ es := by
  induction tr with
  | nil => exact ⟨h, by simp⟩
  | cons step _ ih =>
    obtain ⟨hr, hn⟩ := pinned h step
    obtain ⟨hz, hf⟩ := ih hr
    refine ⟨hz, ?_⟩
    intro t ht
    rcases List.mem_cons.mp ht with he | he
    · exact hn t he.symm
    · exact hf t he

theorem acquired {b : Buffer} {t : Nat} (step : Step g ops s (.read t b) z) :
    root s = some b ∧ root z = some b := by
  cases step
  exact ⟨rfl, rfl⟩

theorem readers {a b : Buffer} {u v : Nat} {s₁ s₂ : State}
    (first : Step g ops s (.read u a) s₁) (middle : Trace g ops s₁ es s₂)
    (second : Step g ops s₂ (.read v b) z) : a = b :=
  Option.some.inj ((lifetime (acquired first).2 middle).1.symm.trans (acquired second).1)

def visible : Event → Option Buffer
  | .read _ b => some b
  | _ => none

-- Each abstract transition refines either an unchanged public slot or
-- one atomic publication. Failed initialization has no public effect.
theorem linearize (step : Step g ops s e z) :
    (root s = root z ∧ (visible e = none ∨ visible e = root s)) ∨
    (root s = none ∧ ∃ t b, e = .publish t ∧ root z = some b) := by
  cases step <;> simp [root, visible]

theorem retry (t u : Nat) (b : Buffer) (hl : Layout g b)
    (hw : b.words = prepare ops g.code) :
    Trace g ops .idle [.beginInit t, .allocate t, .panicInit t,
        .beginInit u, .allocate u, .publish u, .read t b] (.ready b) :=
  .cons (.start t) (.cons (.allocate t b hl hw) (.cons (.drop t b)
    (.cons (.start u) (.cons (.allocate u b hl hw)
      (.cons (.publish u b) (.cons (.read t b) (.nil _)))))))

open NativeRustcVm NativeVm.Transcript

theorem concurrent_entry {t : Nat} {b : Buffer} {future : List Event} {last : State}
    (hsize : g.code.length ≤ 2^34) (history : Trace g ops .idle es s)
    (read : Step g ops s (.read t b) z) (later : Trace g ops z future last)
    (mem : Mem 64) (ctx : UInt64) (areas : NativeVm.Entry.Areas)
    (proof : List UInt8) (observed : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre mem ctx areas proof observed pub)
    (hp : areas.program = b.base) (hl : b.words.length = observed.length)
    (hm : ∀ i (hi : i < b.words.length), wordView mem (wd b.base i) = some b.words[i]) :
    root last = some b ∧ observed = NativeVm.Model.prepare g.code := by
  have safe := trace_safe hsize (by trivial) history
  have retained := (lifetime (acquired read).2 later).1
  cases read
  exact ⟨retained, P510.entry g b hsize safe mem ctx areas proof observed pub he hp hl hm⟩

#print axioms fold_view
#print axioms collection
#print axioms establish
#print axioms consume
#print axioms canonical
#print axioms recover
#print axioms independent
#print axioms all_blocks
#print axioms realized
#print axioms preservation
#print axioms trace_safe
#print axioms pinned
#print axioms lifetime
#print axioms acquired
#print axioms readers
#print axioms linearize
#print axioms retry
#print axioms concurrent_entry
end P511
