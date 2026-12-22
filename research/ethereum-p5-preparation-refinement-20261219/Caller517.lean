import Threads517
import Init517
namespace P517
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516

-- A completed observation by a caller supplies its own reads-from witness.
theorem caller517 {M : Type} {g : Guest} {ops : Ops M} {b : Buffer} {c : Call}
    {events : List Rmw} {x : Nat} {threads : Threads} {m : Mem 64} {z : World}
    (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (execution : Runs events x threads)
    (reader : Nat) (complete : threads reader = .loaded 0)
    (bounds : Ranges c b) (unique : ((P517.init c b).map Prod.fst).Nodup)
    (body : Steps (borrow (startWorld (install m (P517.init c b))) b (install m (P517.init c b))) z) :
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧ Sealed b 1 (projectHeap z) := by
  obtain ⟨_,exec,_⟩ := simulate execution
  obtain ⟨_,rf,seen⟩ := observed_zero execution reader complete
  exact initialized_entry hl hw size exec rf seen reader bounds unique body

#print axioms caller517
end P517
