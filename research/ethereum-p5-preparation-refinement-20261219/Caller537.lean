import Joint537
import Generation535
import Continuation535

namespace NativeRustcVmX64.VmVerifier
open NativeRustcX64 NativeVm NativeRustcVm NativeRustcVm.Top VmAsm.Statement.X64
open Engine535 Mir534 Operational533 Generation535 Storage533 Borrow532
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- External correspondence at a release occurrence. This models an initialized
-- vector at publication and the subsequent storage effects up to entry.
structure Buffer537 where
  before : Memory
  published : Memory
  entry : Memory
  effects : List Effect
  loan : Nat
  writer : Nat

def base537 (b : Buffer537) (p : Nat) := lookup b.entry.heap p 9207808 - 1

structure Linked537 (b : Buffer537) (p tid : Nat) (bc : List UInt64) (w : Array UInt64) : Prop where
  writer : b.writer = tid
  valid : Positive b.before.heap
  bound : b.before.heap.ledger.next < 256
  made : Storage533.run b.before
    (Init534.init b.before.heap.ledger.next p 9207808 b.loan (Model.prepare bc)) = some b.published
  later : Storage533.run b.published b.effects = some b.entry
  held : Effect.life (.finish b.before.heap.ledger.next b.loan) ∉ b.effects
  count : w.toList.length = (Model.prepare bc).length
  read : ∀ i, i < w.toList.length →
    fetch b.entry (withAddr ⟨base537 b p,p⟩ (p+8*i)) (base537 b p) p 9207808 b.loan i = w.toList[i]?

theorem identity537 {b : Buffer537} {p tid : Nat} {bc : List UInt64} {w : Array UInt64}
    (h : Linked537 b p tid bc w) :
    base537 b p = b.before.heap.ledger.next ∧ w.toList = Model.prepare bc := by
  constructor
  · unfold base537
    rw [identify h.valid h.bound h.made h.later h.held]
    rfl
  · apply List.ext_getElem?
    intro i
    by_cases hi : i < w.toList.length
    · have cap := Init534.capacity h.made
      rw [h.count] at hi
      exact (h.read i (by rwa [h.count])).symm.trans
        (borrowed h.valid h.bound h.made h.later h.held i (by omega))
    · have size := h.count
      rw [List.getElem?_eq_none (by omega),List.getElem?_eq_none (by omega)]

theorem caller537 [Host] (hp : AllPlaced)
    {c : Nat → Choice} {n j : Nat} (schedule : Engine535.check c n = true) (reader : j < n)
    (pc : (generate c n j).pc = 800)
    (zero : (observe (lower (generate c n)) j).seen = 0)
    {bytes : Array UInt8} {bytecode : List UInt64} {pub : Vector UInt64 4}
    {a : NativeVm.Entry.Areas} {m : MachineData} {words : Array UInt64}
    (buffers : Nat → Buffer537)
    (link : ∀ r, src (lower (generate c n)) j = some r →
      Linked537 (buffers r) a.program.toNat (c r).tid bytecode words)
    (checked : Platform537.check m a bytes words pub = true)
    (hbc : bytecode.length < 2 ^ 64) :
    ∃ claim r, claim < r ∧ r < j ∧ (c claim).tid = (buffers r).writer ∧
      src (lower (generate c n)) j = some r ∧
      P521.sw (Chain533.ev (lower (generate c n)) n r) (Chain533.ev (lower (generate c n)) n j) ∧
      base537 (buffers r) a.program.toNat = (buffers r).before.heap.ledger.next ∧
      words.toList = Model.prepare bytecode ∧
    Eventually (step1 Host.exe) (fun st ↦ st.pc = retOf m ∧ rspOf st.data = rspOf m + 8#64 ∧
      reg st.data .rax = (if Checks a bytes.toList.length (Model.prepare bytecode).length
        then verdictWord bytes.toList bytecode pub else 0).toBitVec ∧
      NativeRustcVm.SameOutside m.dmem st.data.dmem
        (InAny [⟨a.work.toBitVec, workAreaBytes⟩, frameR m leanvmVerifyStack]) ∧
      Saved m st.data) ⟨m, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  obtain ⟨claim,r,prior,earlier,same,rf,sw⟩ := Continuation535.observed schedule reader pc zero
  have linked := link r rf
  obtain ⟨gen,eq⟩ := identity537 linked
  refine ⟨claim,r,prior,earlier,same.trans linked.writer.symm,rf,sw,gen,eq,?_⟩
  have pre := Platform537.pre537 checked
  rw [eq] at pre
  obtain ⟨stack,ro,entry,sep,apart,got⟩ := pre
  exact canonical536 (NativeRustcVmX64.Top.Leanvm.public537 hp) entry hbc stack ro sep apart got

#print axioms identity537
#print axioms caller537
end NativeRustcVmX64.VmVerifier
