import Semantics513
namespace P514
open P510 P511 P511.Futex P512 P513
open NativeRustcVm NativeVm.Transcript
open P52 (Entry)

-- The occupied operation changes the first matching row. Missing keys
-- are left alone. Its domain condition is explicit in the append theorem.
def lookup (k : UInt64) : List Entry → Option (List UInt64)
  | [] => none
  | (a,v) :: xs => if k = a then some v else lookup k xs

def update (k p : UInt64) : List Entry → List Entry
  | [] => []
  | (a,v) :: xs =>
    if k = a then (a, v ++ [p]) :: xs else (a,v) :: update k p xs

theorem occupied {k p : UInt64} {xs : List Entry} {v : List UInt64}
    (h : lookup k xs = some v) : lookup k (update k p xs) = some (v ++ [p]) := by
  induction xs with
  | nil => simp [lookup] at h
  | cons a xs ih =>
    rcases a with ⟨j,w⟩
    by_cases he : k = j
    · simp [lookup, he] at h
      simp [lookup, update, he, h]
    · simp [lookup, he] at h
      simpa [lookup, update, he] using ih h

theorem unrelated (xs : List Entry) (k p j : UInt64) (ne : j ≠ k) :
    lookup j (update k p xs) = lookup j xs := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    rcases a with ⟨l,w⟩
    by_cases he : k = l
    · subst l
      simp [lookup, update, ne]
    · simp [lookup, update, he, ih]

theorem keys (xs : List Entry) (k p : UInt64) :
    (update k p xs).map Prod.fst = xs.map Prod.fst := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    rcases a with ⟨l,w⟩
    by_cases he : k = l <;> simp [update, he, ih]

theorem repeated (xs : List Entry) (k j : UInt64) (ps : List UInt64) (ne : j ≠ k) :
    lookup j (ps.foldl (fun rows p => update k p rows) xs) = lookup j xs := by
  induction ps generalizing xs with
  | nil => rfl
  | cons p ps ih => rw [List.foldl_cons, ih, unrelated _ _ _ _ ne]

-- Captures are independent prefixes of the pinned Rust loop.
def transitions : List (List Entry × UInt64 × List Entry) :=
  [(case3.2.1,3,case4.2.1),
   (case15.2.1,15,case16.2.1), (case16.2.1,16,case17.2.1),
   (case17.2.1,17,case18.2.1)]

def valid (t : List Entry × UInt64 × List Entry) :=
  (lookup 9 t.1).isSome && update 9 t.2.1 t.1 == t.2.2

set_option maxHeartbeats 2000000 in
theorem captured : transitions.all valid = true := by decide +kernel

theorem observed_frame (t : List Entry × UInt64 × List Entry) (h : t ∈ transitions) :
    (∃ v, lookup 9 t.1 = some v ∧ lookup 9 t.2.2 = some (v ++ [t.2.1])) ∧
    (∀ j, j ≠ 9 → lookup j t.2.2 = lookup j t.1) ∧
    t.2.2.map Prod.fst = t.1.map Prod.fst := by
  have hc := (List.all_eq_true.mp captured) t h
  simp only [valid, Bool.and_eq_true, beq_iff_eq] at hc
  rw [← hc.2]
  obtain ⟨v, hv⟩ := Option.isSome_iff_exists.mp hc.1
  exact ⟨⟨v,hv,occupied hv⟩, unrelated _ _ _, keys _ _ _⟩


-- An executable monitor for the linearization events of one static cell.
-- Start with arbitrary prior timestamps. One logical write per initialized
-- location advances its clock. A failed candidate leaves no public packet.
structure Image where
  data : Buffer
  versions : Versions
  writer : View

def fill (old : Versions) (b : Buffer) : Image :=
  let now := fun i => if i < b.words.length then old.last i + 1 else old.last i
  let value := fun i t =>
    if t = old.last i + 1 then b.words[i]?.getD 0 else old.value i t
  ⟨b, ⟨now, value⟩, now⟩

inductive Cache where
  | empty
  | privateData (x : Image)
  | sent (x : Image) (msg : Message)

def swap (id : Nat) (x : Image) : Cache :=
  .sent x ⟨id, x.writer, quoted512.getD 11 0 == 2⟩

-- The monitor takes the candidate from the post-allocation local state.
-- Validity of control flow is discharged separately by the Action relation.
def advance (old : Versions) (id : Nat) (c : Cache) (e : Event) (after : Local) : Cache :=
  match e, after, c with
  | .allocate _, .allocated _ _ b, _ => .privateData (fill old b)
  | .panicInit _, _, _ => .empty
  | .publish _, _, .privateData x => swap id x
  | _, _, _ => c

def mirror (old : Versions) (id : Nat) : Local → Cache
  | .free _ | .running _ _ => .empty
  | .allocated _ _ b | .written _ _ b => .privateData (fill old b)
  | .complete b => swap id (fill old b)

variable {M : Type} {g : Guest} {ops : Ops M} {s z : Local} {e : Event}

theorem follows (old : Versions) (id : Nat) (a : Action g ops s e z) :
    advance old id (mirror old id s) e z = mirror old id z := by
  cases a <;> rfl

def tick (old : Versions) (id : Nat) (c : Cache) (ev : Event × Local) :=
  advance old id c ev.1 ev.2

-- The projected event list has a compatible concrete sequence of post-states.
theorem replay {es : List Event} (old : Versions) (id : Nat) (h : History g ops s es z) :
    ∃ log : List (Event × Local), log.map Prod.fst = es ∧
      log.foldl (tick old id) (mirror old id s) = mirror old id z := by
  induction h with
  | nil => exact ⟨[], rfl, rfl⟩
  | @cons a m t ev rest step _ ih =>
    obtain ⟨log, he, hr⟩ := ih
    refine ⟨(ev,m) :: log, by simp [he], ?_⟩
    rw [List.foldl_cons, tick, follows old id step]
    exact hr

def loadPacket (prior : View) : Cache → Option (Message × View)
  | .sent _ msg => some (msg, receive prior msg (quoted512.getD 12 0 == 1))
  | _ => none

def packetFor (old : Versions) (id : Nat) (b : Buffer) : Message :=
  ⟨id, (fill old b).writer, quoted512.getD 11 0 == 2⟩

def reader (old : Versions) (id : Nat) (b : Buffer) (prior : View) :=
  receive prior (packetFor old id b) (quoted512.getD 12 0 == 1)

theorem released {es : List Event} {b : Buffer} (old : Versions) (id : Nat)
    (prior : View) (h : History g ops (.free false) es (.complete b)) :
    ∃ log : List (Event × Local), log.map Prod.fst = es ∧
      loadPacket prior (log.foldl (tick old id) .empty) =
        some (packetFor old id b, reader old id b prior) := by
  obtain ⟨log, he, hr⟩ := replay old id h
  refine ⟨log, he, ?_⟩
  change loadPacket prior (log.foldl (tick old id) (mirror old id (.free false))) = _
  rw [hr]
  rfl

theorem joined (old : Versions) (id : Nat) (b : Buffer) (prior : View)
    (i : Nat) (bound : prior i ≤ old.last i) (hi : i < b.words.length) :
    reader old id b prior i = old.last i + 1 := by
  simp [reader, receive, packetFor, quoted512, fill, hi]
  omega

theorem latest (old : Versions) (b : Buffer) (i : Nat) (hi : i < b.words.length) :
    (fill old b).versions.value i ((fill old b).versions.last i) = b.words[i] := by
  simp [fill, hi]

-- Memory realization stays external. The read timestamp is computed by
-- the successful acquire, with no supplied release flag or snapshot proof.
def Realizes (w : World) (b : Buffer) (mem : Mem 64) (old : Versions) (prior : View) :=
  ∀ i, i < b.words.length → wordView mem (wd b.base i) =
    some ((fill old b).versions.value i (reader old w.next b prior i))

def publication {w : World} {b : Buffer} {mem : Mem 64} {old : Versions} {prior : View}
    (bound : ∀ i, prior i ≤ old.last i) (hm : Realizes w b mem old prior) :
    Publication w b mem where
  vs := (fill old b).versions
  prior := prior
  msg := packetFor old w.next b
  identity := rfl
  release := rfl
  initialized := latest old b
  snapshot _ _ := rfl
  reads i hi := by
    refine ⟨_, ⟨reader old w.next b prior i, Nat.le_refl _, ?_, rfl⟩, hm i hi⟩
    rw [joined old w.next b prior i (bound i) hi]
    simp [fill, hi]


-- Ten ABI slots, with the four public words grouped together.
structure Wire where
  proof : UInt64
  proofLen : UInt64
  program : UInt64
  programLen : UInt64
  publicWords : Vector UInt64 4
  work : UInt64
  workLen : UInt64
  deriving DecidableEq

structure Origins where
  proof : Pointer
  program : Pointer
  work : Pointer

def encode (o : Origins) (bytes words : Nat) (pub : Vector UInt64 4) (work : UInt64) : Wire :=
  ⟨o.proof.addr, bytes.toUInt64, o.program.addr, words.toUInt64, pub, o.work.addr, work⟩

def wire (a : NativeVm.Entry.Areas) (proof : List UInt8)
    (xs : List UInt64) (pub : Vector UInt64 4) : Wire :=
  ⟨a.proof, proof.length.toUInt64, a.program, xs.length.toUInt64, pub, a.work, a.workCount⟩

def bind (o : Origins) (bytes words : Nat) (pub : Vector UInt64 4) (work : UInt64)
    (x : Wire) : Option Origins :=
  if x = encode o bytes words pub work then some o else none

theorem retained {o out : Origins} {bytes words : Nat} {pub : Vector UInt64 4}
    {work : UInt64} {x : Wire} :
    bind o bytes words pub work x = some out ↔
      x = encode o bytes words pub work ∧ o = out := by
  unfold bind
  split <;> simp_all

theorem reject_edit {o : Origins} {bytes words : Nat} {pub : Vector UInt64 4}
    {work : UInt64} {x : Wire} (h : x ≠ encode o bytes words pub work) :
    bind o bytes words pub work x = none := by simp [bind, h]

-- Exact addresses never recover generations. Rebinding the same numbers
-- to other live borrows returns the new origins.
theorem address_only (p a d : Pointer) (other : Nat) (n m : Nat)
    (pub : Vector UInt64 4) (work : UInt64) :
    bind ⟨p,⟨other,a.addr⟩,d⟩ n m pub work (encode ⟨p,a,d⟩ n m pub work) =
      some ⟨p,⟨other,a.addr⟩,d⟩ :=
  retained.mpr ⟨rfl,rfl⟩

theorem counts {n m : Nat} (hn : n < 2^64) (hm : m < 2^64)
    (eq : n.toUInt64 = m.toUInt64) : n = m := by
  have he := congrArg UInt64.toNat eq
  change (UInt64.ofNat n).toNat = (UInt64.ofNat m).toNat at he
  rwa [UInt64.toNat_ofNat', UInt64.toNat_ofNat', Nat.mod_eq_of_lt hn,
    Nat.mod_eq_of_lt hm] at he

-- Reconstruct a post-state log matching every sampled atomic word.
theorem sampled {ws : List Nat} (old : Versions) (id : Nat) (h : Samples g ops s ws z) :
    ∃ log : List (Event × Local), ws = word s :: log.map (fun a => word a.2) ∧
      log.foldl (tick old id) (mirror old id s) = mirror old id z := by
  induction h with
  | endAt => exact ⟨[], rfl, rfl⟩
  | @next a m t ev rest step _ ih =>
    obtain ⟨log, he, hr⟩ := ih
    refine ⟨(ev,m) :: log, by simp [he], ?_⟩
    change log.foldl (tick old id) (advance old id (mirror old id a) ev m) = _
    rw [follows old id step]
    exact hr

theorem contention (g : Guest) (o : Ops M) (first last : Buffer)
    (lf : Layout g first) (wf : first.words = P511.prepare o g.code)
    (ll : Layout g last) (wl : last.words = P511.prepare o g.code)
    (old : Versions) (id : Nat) (prior : View) :
    ∃ log : List (Event × Local), observed512 = 3 :: log.map (fun a => word a.2) ∧
      loadPacket prior (log.foldl (tick old id) .empty) =
        some (packetFor old id last, reader old id last prior) := by
  obtain ⟨log, he, hr⟩ := sampled old id (P512.replay g o first last lf wf ll wl)
  refine ⟨log, he, ?_⟩
  change loadPacket prior (log.foldl (tick old id) (mirror old id (.free false))) = _
  rw [hr]
  rfl

-- All ten slots read from the actual upstream predicate.
def readWire (m : Mem 64) (ctx : UInt64) : Option Wire := do
  let p ← wordView m (wd ctx 0)
  let n ← wordView m (wd ctx 1)
  let a ← wordView m (wd ctx 2)
  let l ← wordView m (wd ctx 3)
  let x ← wordView m (wd ctx 4)
  let y ← wordView m (wd ctx 5)
  let z ← wordView m (wd ctx 6)
  let t ← wordView m (wd ctx 7)
  let d ← wordView m (wd ctx 8)
  let c ← wordView m (wd ctx 9)
  return ⟨p,n,a,l,#v[x,y,z,t],d,c⟩

theorem context {m : Mem 64} {ctx : UInt64} {a : NativeVm.Entry.Areas}
    {proof : List UInt8} {result : List UInt64} {pub : Vector UInt64 4}
    (h : NativeVm.Entry.EntryPre m ctx a proof result pub) :
    readWire m ctx = some (wire a proof result pub) := by
  have v : #v[pub[0],pub[1],pub[2],pub[3]] = pub := by
    apply Vector.ext
    intro i hi
    have hc : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hc with rfl | rfl | rfl | rfl <;> rfl
  unfold readWire
  rw [h.proofPtr, h.proofLen, h.programPtr, h.programLen, h.workPtr, h.workCount]
  have h0 : wordView m (wd ctx 4) = some pub[0] := h.pubWords 0 (by decide)
  have h1 : wordView m (wd ctx 5) = some pub[1] := h.pubWords 1 (by decide)
  have h2 : wordView m (wd ctx 6) = some pub[2] := h.pubWords 2 (by decide)
  have h3 : wordView m (wd ctx 7) = some pub[3] := h.pubWords 3 (by decide)
  rw [h0,h1,h2,h3]
  change some (Wire.mk a.proof proof.length.toUInt64 a.program result.length.toUInt64
    #v[pub[0],pub[1],pub[2],pub[3]] a.work a.workCount) = _
  rw [v]
  rfl

theorem bridge {b : Buffer} {w entry z' : World} {mem : Mem 64}
    {past : List Event} {old : Versions} {prior : View}
    (size : g.code.length ≤ 2^34) (tr : History g ops (.free false) past (.complete b))
    (fresh : Fresh w b) (bound : ∀ i, prior i ≤ old.last i)
    (hm : Realizes w b mem old prior)
    (before : Steps (borrow w b mem) entry) (body : Steps entry z')
    (ctx : UInt64) (areas : NativeVm.Entry.Areas) (proof : List UInt8)
    (result : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre entry.mem ctx areas proof result pub)
    (p d : Pointer) (work : UInt64) (out : Origins)
    (ok : (readWire entry.mem ctx).bind
      (bind ⟨p,⟨w.next,b.base⟩,d⟩ proof.length b.words.length pub work) = some out) :
    out.program.generation = w.next ∧ areas.proof = p.addr ∧ areas.work = d.addr ∧
    areas.workCount = work ∧ result = NativeVm.Model.prepare g.code ∧
    Sealed b w.next (projectHeap z') := by
  rw [context he] at ok
  change bind ⟨p,⟨w.next,b.base⟩,d⟩ proof.length b.words.length pub work
    (wire areas proof result pub) = some out at ok
  obtain ⟨eq, rfl⟩ := retained.mp ok
  have hv := (retention size tr rfl rfl (.nil _)).1
  have len := hv.1.2.2.2.1
  have fits := hv.1.2.2.2.2.1
  have hn : b.words.length < 2^64 := by omega
  have hl : b.words.length = result.length :=
    counts hn he.n64 (congrArg Wire.programLen eq).symm
  exact ⟨rfl, congrArg Wire.proof eq, congrArg Wire.work eq, congrArg Wire.workLen eq,
    composition size tr rfl rfl fresh (publication bound hm) before body ctx areas
      proof result pub he (congrArg Wire.program eq) hl⟩

#print axioms occupied
#print axioms unrelated
#print axioms keys
#print axioms repeated
#print axioms captured
#print axioms observed_frame
#print axioms follows
#print axioms replay
#print axioms released
#print axioms joined
#print axioms latest
#print axioms retained
#print axioms reject_edit
#print axioms address_only
#print axioms counts
#print axioms sampled
#print axioms contention
#print axioms context
#print axioms bridge
end P514
