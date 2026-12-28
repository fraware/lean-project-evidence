import Projection518
import Places526
namespace P526
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518

-- The buffer consumed by entry is obtained from the modeled slot.
-- The address association and the machine layout are explicit premises.
theorem entryFromSlot {k : Key} {p : Place} {s : Storage Buffer}
    {b out : Buffer} {c : Call} {xs : Writes} {r : P518.Observation}
    {M : Type} {g : Guest} {ops : Ops M} {events : List Rmw}
    (m : Mem 64) (source : publish k p b = some (s,out))
    (objectAt : k.allocation = b.objectAddr.toNat)
    (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (ord : predecessor events) (ctrl : LocalOK events)
    (rf : ReadsFrom events r) (done : r.value = 0)
    (bounds : Ranges c b) (safe : Scratch c xs) :
    p = P526.slot k ∧ k.allocation = out.objectAddr.toNat ∧ s = heldSlot k out ∧
    retire s = none ∧ write s p = none ∧ r.index = 0 ∧
    EntryPre (install m (P517.init c out)) c.ctx (areas c out) c.bytes out.words c.pub ∧
    out.words = NativeVm.Model.prepare g.code ∧
    Sealed out 1 (projectHeap (held out (install (install m (P517.init c out)) xs))) := by
  obtain ⟨hp,hs,hy⟩ := (exactMove k p b s out).mp source
  subst out
  subst s
  exact ⟨hp,objectAt,rfl,(retained k b p).1,(retained k b p).2.2.1,
    observedCaller m hl hw size ord ctrl rf done bounds safe⟩

#print axioms entryFromSlot

-- Specialize the returned slot loan to the actual Buffer type.
-- The write path is computed in the two pinned place slices.
theorem entryFromSlice (d : Bool) {k : Key} {b : Buffer}
    {c : Call} {xs : Writes} {r : P518.Observation}
    {M : Type} {g : Guest} {ops : Ops M} {events : List Rmw}
    (m : Mem 64) (objectAt : k.allocation = b.objectAddr.toNat)
    (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (ord : predecessor events) (ctrl : LocalOK events)
    (rf : ReadsFrom events r) (done : r.value = 0)
    (bounds : Ranges c b) (safe : Scratch c xs) :
    ∃ (s : Storage Buffer) (out : Buffer),
      fromSlice d .ok k b = some (s,out) ∧ out = b ∧
      retire s = none ∧ write s (P526.slot k) = none ∧ r.index = 0 ∧
      EntryPre (install m (P517.init c out)) c.ctx (areas c out) c.bytes out.words c.pub ∧
      out.words = NativeVm.Model.prepare g.code ∧
      Sealed out 1 (projectHeap (held out (install (install m (P517.init c out)) xs))) := by
  have source := delivered d k b
  refine ⟨heldSlot k b,b,source,rfl,?_⟩
  unfold fromSlice at source
  rw [P526.success] at source
  have e : instantiate k (P526.slot root) = P526.slot k := by simp [P526.slot,instantiate]
  have pub : publish k (P526.slot k) b = some (heldSlot k b,b) := by
    rw [← e]
    exact source
  exact (entryFromSlot m pub objectAt hl hw size ord ctrl rf done bounds safe).2.2.2

#print axioms entryFromSlice
end P526
