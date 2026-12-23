import Coherence518
import Ranges518
namespace P518
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517

-- Scratch effects are byte stores in reverse chronological order.
-- The world tracks only the shared program loan, as in P5.16.
def Scratch (c : Call) (xs : Writes) :=
  ∀ a v, (a,v) ∈ xs → c.scratch.addr.toNat ≤ a.toNat ∧
    a.toNat < c.scratch.addr.toNat + 8*c.count.toNat

variable {b : Buffer} {c : Call} {xs : Writes} {m : Mem 64}

theorem untouched (a : Addr) (outside : ∀ v, (a,v) ∉ xs) :
    (install m xs).get? a = m.get? a := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
    obtain ⟨k,v⟩ := p
    have ne : k ≠ a := by
      intro e
      subst k
      exact outside v List.mem_cons_self
    have tail : ∀ w, (a,w) ∉ rest := fun w h => outside w (List.mem_cons_of_mem _ h)
    simpa [install,Std.ExtHashMap.getElem?_insert,ne] using ih tail

theorem frozen (bounds : Ranges c b) (safe : Scratch c xs)
    (p : UInt64) (inside : region b p) :
    wordView (install m xs) p = wordView m p := by
  obtain ⟨i,hi,rfl⟩ := inside
  obtain ⟨_,_,_,_,fit,_,_,_,_,_,_,sep⟩ := bounds
  unfold ApartN at sep
  have addr : (wd b.base i).toBitVec.toNat = b.base.toNat + 8*i := by
    change (b.base + UInt64.ofNat (8*i)).toNat = _
    rw [UInt64.toNat_add,UInt64.toNat_ofNat']
    omega
  unfold wordView Mem.loadBytes
  congr 2
  apply List.map_congr_left
  intro j hj
  apply untouched
  intro v hv
  obtain ⟨lo,up⟩ := safe _ _ hv
  have lt := List.mem_range.mp hj
  rw [BitVec.toNat_add,addr,BitVec.toNat_ofNat] at lo up
  omega

noncomputable def held (b : Buffer) (m : Mem 64) :=
  borrow (startWorld m) b m

theorem scratchSteps (bounds : Ranges c b) (safe : Scratch c xs) :
    Steps (held b m) (held b (install m xs)) := by
  classical
  -- Express the entire untracked region as the possible change set.
  refine .next (.change (fun p => ¬ region b p) ?_ ?_ rfl : Access (held b m) (held b (install m xs))) (.stop _)
  · intro p id hp ownerEq
    simp [held,borrow,startWorld,hp] at ownerEq
  · intro p hp
    exact ⟨rfl,frozen bounds safe p (Classical.byContradiction hp)⟩

theorem caller518 {M : Type} {g : Guest} {ops : Ops M} {events : List Rmw}
    (m : Mem 64) (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (execution : valid events)
    (complete : ∃ a ∈ events, a.new = 0) (reader : Nat)
    (bounds : Ranges c b) (safe : Scratch c xs) :
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧
    Sealed b 1 (projectHeap (held b (install (install m (P517.init c b)) xs))) := by
  obtain ⟨p,h,read⟩ := completed_read execution complete reader
  exact caller517 hl hw size h reader read bounds (distinct bounds hl.2.2.2.1)
    (scratchSteps bounds safe)

#print axioms untouched
#print axioms frozen
#print axioms scratchSteps
#print axioms caller518
end P518
