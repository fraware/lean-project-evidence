import Chain538

namespace NativeRustcVmX64.VmVerifier
open NativeRustcX64 NativeVm NativeRustcVm NativeRustcVm.Top VmAsm.Statement.X64
open Engine535 Mir534 Operational533 Generation535 Storage533 Borrow532
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Compute the only completed publication in the prefix before j. Source
-- selection is independent of the modeled reader's reads-from choice.
def releases538 (p : Schedule) (j : Nat) : List Nat :=
  (List.range j).filter fun r => match (p r).kind with
    | .swap 0 => true
    | _ => false

def unique538 (p : Schedule) (j : Nat) : Option Nat :=
  match releases538 p j with
  | [r] => some r
  | _ => none

theorem selected538 {p : Schedule} {j r t : Nat}
    (lt : t < j) (release : (p t).kind = .swap 0)
    (ok : unique538 p j = some r) : t = r := by
  have mem : t ∈ releases538 p j := by simp [releases538,lt,release]
  unfold unique538 at ok
  split at ok
  · rename_i i eq
    rw [eq] at mem
    have a : t = i := by simpa using mem
    exact a.trans (Option.some.inj ok)
  · contradiction

def valid538 (h : Heap) : Bool :=
  (List.range h.ledger.next).all fun j => (h.ledger.cell j).isNone || decide (0 < h.extent j)

theorem positive538 {h : Heap} (v : valid538 h = true) : Positive h := by
  intro j hj p hp
  have e := List.all_eq_true.mp v j (List.mem_range.mpr hj)
  simpa [hp] using e

def allowed538 (k loan : Nat) (es : List Effect) : Bool :=
  es.all fun e => match e with
    | .life event => decide (event ≠ Event.finish k loan)
    | .write .. => true

theorem held538 {k loan : Nat} {es : List Effect} (ok : allowed538 k loan es = true) :
    Effect.life (.finish k loan) ∉ es := by
  intro h
  have bad := List.all_eq_true.mp ok _ h
  simp at bad

structure Input538 where
  before : Storage533.Memory
  base : Nat
  loan : Nat
  effects : List Effect

-- The effect list spans publication to entry. The scheduled publication
-- fixes writer identity. The init transition creates all payload cells.
def build538 (x : Input538) (xs : List UInt64) (tid : Nat) : Option Buffer537 :=
  let k := x.before.heap.ledger.next
  if valid538 x.before.heap && decide (k < 256) && allowed538 k x.loan x.effects then
    match Storage533.run x.before (Init534.init k x.base 9207808 x.loan xs) with
    | none => none
    | some u =>
      match Storage533.run u x.effects with
      | none => none
      | some t => some ⟨x.before,u,t,x.effects,x.loan,tid⟩
  else none

def run538 (p : Schedule) (j : Nat) (x : Input538) (xs : List UInt64) :
    Option (Nat × Buffer537) := do
  let r ← unique538 p j
  let b ← build538 x xs (p r).tid
  return (r,b)

-- A failed fetch has a sentinel here. The proof below derives equality of
-- the Option-valued reads before using getD, including for zero words.
def read538 (b : Buffer537) (p n : Nat) : Array UInt64 :=
  let k := base537 b p
  (List.ofFn fun i : Fin n =>
    (fetch b.entry (withAddr ⟨k,p⟩ (p+8*i.val)) k p 9207808 b.loan i.val).getD 0).toArray

theorem storage538 {x : Input538} {bc : List UInt64} {tid : Nat} {b : Buffer537}
    (ok : build538 x (Model.prepare bc) tid = some b) :
    Linked537 b x.base tid bc (read538 b x.base (Model.prepare bc).length) := by
  unfold build538 at ok
  dsimp only at ok
  split at ok
  · rename_i guards
    simp only [Bool.and_eq_true,decide_eq_true_eq] at guards
    split at ok
    · contradiction
    · rename_i u made
      split at ok
      · contradiction
      · rename_i t later
        cases ok
        have v := positive538 guards.1.1
        have keep := held538 guards.2
        refine ⟨rfl,v,guards.1.2,made,later,keep,?_,?_⟩
        · simp [read538]
        · intro i hi
          have size : i < (Model.prepare bc).length := by simpa [read538] using hi
          have cap := Init534.capacity made
          have hit := borrowed v guards.1.2 made later keep i (by omega)
          let z : Buffer537 := ⟨x.before,u,t,x.effects,x.loan,tid⟩
          let k := base537 z x.base
          have e : fetch z.entry (withAddr ⟨k,x.base⟩ (x.base+8*i)) k x.base 9207808 z.loan i =
              some ((Model.prepare bc)[i]) := hit.trans (List.getElem?_eq_getElem size)
          rw [List.getElem?_eq_getElem hi]
          change fetch z.entry (withAddr ⟨k,x.base⟩ (x.base+8*i)) k x.base 9207808 z.loan i =
            some ((read538 z x.base (Model.prepare bc).length).toList[i])
          simp [read538]
          change fetch z.entry (withAddr ⟨k,x.base⟩ (x.base+8*i)) k x.base 9207808 z.loan i =
            some ((fetch z.entry (withAddr ⟨k,x.base⟩ (x.base+8*i)) k x.base 9207808 z.loan i).getD 0)
          rw [e]; rfl
  · contradiction

theorem resolved538 {p : Schedule} {j r t : Nat} {b : Buffer537}
    {x : Input538} {xs : List UInt64}
    (lt : t < j) (release : (p t).kind = .swap 0)
    (ok : run538 p j x xs = some (r,b)) : t = r ∧ build538 x xs (p r).tid = some b := by
  cases eq : unique538 p j with
  | none => simp [run538,eq] at ok
  | some a =>
    cases eb : build538 x xs (p a).tid with
    | none => simp [run538,eq,eb] at ok
    | some u =>
      simp [run538,eq,eb] at ok
      obtain ⟨rfl,rfl⟩ := ok
      exact ⟨selected538 lt release eq,eb⟩

theorem caller538 [Host] (hp : AllPlaced)
    {c : Nat → Choice} {n j : Nat} (schedule : Engine535.check c n = true) (reader : j < n)
    (pc : (generate c n j).pc = 800)
    (zero : (observe (lower (generate c n)) j).seen = 0)
    {bytes : Array UInt8} {bytecode : List UInt64} {pub : Vector UInt64 4}
    {a : NativeVm.Entry.Areas} {m : MachineData} {r : Nat} {b : Buffer537}
    {x : Input538} (ptr : x.base = a.program.toNat)
    (run : run538 (lower (generate c n)) j x (Model.prepare bytecode) = some (r,b))
    (checked : Platform537.check m a bytes (read538 b x.base (Model.prepare bytecode).length) pub = true)
    (hbc : bytecode.length < 2 ^ 64) :
    ∃ claim, claim < r ∧ r < j ∧ (c claim).tid = b.writer ∧
      src (lower (generate c n)) j = some r ∧
      P521.sw (Chain533.ev (lower (generate c n)) n r) (Chain533.ev (lower (generate c n)) n j) ∧
      base537 b a.program.toNat = b.before.heap.ledger.next ∧
      (read538 b x.base (Model.prepare bytecode).length).toList = Model.prepare bytecode ∧
    Eventually (step1 Host.exe) (fun st ↦ st.pc = retOf m ∧ rspOf st.data = rspOf m + 8#64 ∧
      reg st.data .rax = (if Checks a bytes.toList.length (Model.prepare bytecode).length
        then verdictWord bytes.toList bytecode pub else 0).toBitVec ∧
      NativeRustcVm.SameOutside m.dmem st.data.dmem
        (InAny [⟨a.work.toBitVec, workAreaBytes⟩, frameR m leanvmVerifyStack]) ∧
      Saved m st.data) ⟨m, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  let q := generate c n
  have load : (lower q j).kind = .load := by
    simp [q,lower,decode,pc,Mir534.code,P525.fastBlock800,Mir534.evalBlock]
  obtain ⟨claim,t,prior,earlier,_,same,_,release,rf,_,sw,_⟩ :=
    Chain533.completed (simulation (simulate schedule)) reader load zero
  obtain ⟨rfl,built⟩ := resolved538 earlier release run
  have linked := storage538 (bc := bytecode) built
  obtain ⟨gen,eq⟩ := identity537 linked
  have tid := (Continuation535.source schedule (Nat.lt_trans prior (Nat.lt_trans earlier reader))).1
  refine ⟨claim,prior,earlier,tid.symm.trans (same.trans linked.writer.symm),rf,sw,?_,eq,?_⟩
  · rw [← ptr]; exact gen
  have pre := Platform537.pre537 checked
  rw [eq] at pre
  obtain ⟨stack,ro,entry,sep,apart,got⟩ := pre
  exact canonical536 (NativeRustcVmX64.Top.Leanvm.public538 hp) entry hbc stack ro sep apart got

#print axioms selected538
#print axioms storage538
#print axioms resolved538
#print axioms caller538
end NativeRustcVmX64.VmVerifier
