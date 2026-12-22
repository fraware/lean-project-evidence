import Entry515
import AtomicData515
namespace P515
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514

variable {M : Type} {g : Guest} {ops : Ops M} {b : Buffer}
  (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)

-- tid, opcode, observed, replacement, success order, failure order.
-- Only committed changes, private allocation/store markers and completed
-- reads are in the alphabet. Omitted polling is outside the result.
def decodeOp (hl : Layout g b) (hw : b.words = P511.prepare ops g.code) : (s : Local) → List Nat →
    Option {r : Event × Local // Action g ops s r.1 r.2}
  | .free p, [u,1,x,1,1,1] =>
    if x = word (.free p) then some ⟨(.beginInit u,.running u false), .cas u p⟩ else none
  | .running t q, [u,2,x,2,2,0] =>
    if t = u ∧ x = word (.running t q) then some ⟨(.panicInit t,.free true), .panic t q⟩ else none
  | .running t q, [u,3,x,y,0,0] =>
    if t = u ∧ x = word (.running t q) ∧ x = y then
      some ⟨(.allocate t,.allocated t q b), .alloc t q b hl hw⟩ else none
  | .running t false, [u,1,1,5,0,1] =>
    if t ≠ u then some ⟨(.waitFor u,.running t true), .queue t u⟩ else none
  | .allocated t false a, [u,1,1,5,0,1] =>
    if t ≠ u then some ⟨(.waitFor u,.allocated t true a), .queueAlloc t u a⟩ else none
  | .allocated t q a, [u,4,x,y,0,0] =>
    if t = u ∧ x = word (.allocated t q a) ∧ x = y then
      some ⟨(.waitFor t,.written t q a), .write t q a⟩ else none
  | .written t false a, [u,1,1,5,0,1] =>
    if t ≠ u then some ⟨(.waitFor u,.written t true a), .queueWritten t u a⟩ else none
  | .written t q a, [u,2,x,0,2,0] =>
    if t = u ∧ x = word (.written t q a) then
      some ⟨(.publish t,.complete a), .release t q a⟩ else none
  | .complete a, [u,6,0,0,1,0] =>
    some ⟨(.read u a,.complete a), .acquire u (.complete a) a rfl rfl⟩
  | _, _ => none

def replayOps (hl : Layout g b) (hw : b.words = P511.prepare ops g.code) (s : Local) : List (List Nat) → Option Local
  | [] => some s
  | op :: rest =>
    match decodeOp hl hw s op with
    | none => none
    | some r => replayOps hl hw r.val.2 rest

theorem decoded {s z : Local} {xs : List (List Nat)}
    (ok : replayOps hl hw s xs = some z) : ∃ es, History g ops s es z := by
  induction xs generalizing s with
  | nil =>
    simp [replayOps] at ok
    subst z
    exact ⟨[], .nil s⟩
  | cons op rest ih =>
    cases h : decodeOp hl hw s op with
    | none => simp [replayOps, h] at ok
    | some r =>
      simp only [replayOps, h] at ok
      obtain ⟨es, hist⟩ := ih ok
      exact ⟨_, .cons r.property hist⟩

theorem observed : replayOps hl hw (.free false) ops515 = some (.complete b) := by rfl

theorem rejects_relaxed (t : Nat) :
    replayOps hl hw (.complete b) [[t,6,0,0,0,0]] = none ∧
    replayOps hl hw (.written t true b) [[t,2,5,0,0,0]] = none := by
  exact ⟨rfl,rfl⟩

variable {l : Ledger} {c : Call} {m : Mem 64}
  {w entry z : World} {old : Versions} {prior : View}

theorem fromOps {xs : List (List Nat)}
    (ok : replayOps hl hw (.free false) xs = some (.complete b))
    (size : g.code.length ≤ 2^34)
    (fresh : Fresh w b) (initial : Stored m b.base b.words)
    (bound : ∀ i, prior i ≤ old.last i)
    (pre : Steps (borrow w b m) entry) (body : Steps entry z)
    (alloc : Allocations l c b entry.mem) :
    EntryPre entry.mem c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧ Sealed b w.next (projectHeap z) := by
  obtain ⟨_, tr⟩ := decoded hl hw ok
  exact caller size tr fresh initial bound pre body alloc


-- A successful terminal replay supplies a publication packet. Every
-- permitted read of a covered location sees its initialized value.
theorem visibility515 (old : Versions) (id : Nat) (prior : View)
    (bound : ∀ i, prior i ≤ old.last i) {xs : List (List Nat)}
    (ok : replayOps hl hw (.free false) xs = some (.complete b)) :
    ∃ log : List (Event × Local),
      History g ops (.free false) (log.map Prod.fst) (.complete b) ∧
      loadPacket prior (log.foldl (tick old id) .empty) =
        some (packetFor old id b, reader old id b prior) ∧
      ∀ i (hi : i < b.words.length) (x : UInt64),
        Read (fill old b).versions (reader old id b prior) i x ↔ x = b.words[i] := by
  obtain ⟨es, hist⟩ := decoded hl hw ok
  obtain ⟨log, he, packetEq⟩ := released old id prior hist
  refine ⟨log, he.symm ▸ hist, packetEq, ?_⟩
  intro i hi x
  have eq : reader old id b prior i = (fill old b).versions.last i := by
    rw [joined old id b prior i (bound i) hi]
    simp [fill, hi]
  constructor
  · rintro ⟨ts, lo, high, value⟩
    rw [eq] at lo
    have tsEq := Nat.le_antisymm high lo
    rw [tsEq, latest old b i hi] at value
    exact value.symm
  · intro hx
    exact ⟨_, Nat.le_of_eq eq, Nat.le_refl _, (latest old b i hi).trans hx.symm⟩

#print axioms decoded
#print axioms observed
#print axioms rejects_relaxed
#print axioms fromOps
#print axioms visibility515
end P515
