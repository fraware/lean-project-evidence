import Closed536

namespace NativeRustcVmX64.Platform537
open NativeRustcX64 NativeRustcVm.Data NativeRustcVm.Top
open NativeVm.Entry
set_option linter.concreteInstances false
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Test each byte once, using array indexing for the expected values.
def bytes (d : DataMem) (p : BitVec 64) (xs : List UInt8) : Bool :=
  let a := xs.toArray
  (List.finRange a.size).all fun i => decide (d.get? (p + BitVec.ofNat 64 i.val) = some a[i])

theorem bytes_sound {d : DataMem} {p : BitVec 64} {xs : List UInt8}
    (h : bytes d p xs = true) : BytesAt d p xs := by
  intro i hi
  unfold bytes at h
  have bound : i < xs.toArray.size := by simpa using hi
  have e := List.all_eq_true.mp h ⟨i,bound⟩ (by simp)
  simpa using e

def stack (m : MachineData) (n : Nat) : Bool :=
  decide (n ≤ (rspOf m).toNat) && decide ((rspOf m).toNat + 8 ≤ 2^64) &&
  (List.range (n+8)).all fun i =>
    (m.dmem.get? (rspOf m - BitVec.ofNat 64 n + BitVec.ofNat 64 i)).isSome

theorem stack_sound {m : MachineData} {n : Nat} (h : stack m n = true) : StackOk m n := by
  simp only [stack,Bool.and_eq_true,decide_eq_true_eq] at h
  exact ⟨h.1.1,h.1.2,fun i hi => List.all_eq_true.mp h.2 i (List.mem_range.mpr hi)⟩

def apart (p : BitVec 64) (n : Nat) (q : BitVec 64) (t : Nat) : Bool :=
  decide (p.toNat + n ≤ q.toNat ∨ q.toNat + t ≤ p.toNat)

theorem sep {p q : BitVec 64} {n t : Nat} (h : apart p n q t = true) :
    Apart p n q t := by
  unfold Apart
  exact of_decide_eq_true h

theorem exhaustive (t : Item) : t ∈ Item.all := by cases t <;> decide +kernel

variable [Host]

def constants (m : MachineData) (n : Nat) : Bool :=
  Item.all.all fun t =>
    bytes m.dmem (rodataAddr t) t.bytes &&
    decide ((rodataAddr t).toNat + t.bytes.length ≤ 2^64) &&
    apart (rodataAddr t) t.bytes.length (stackBelow m n) (n+8)

theorem constants_sound {m : MachineData} {n : Nat} (h : constants m n = true) :
    RodataAt m n := by
  intro t
  have c := List.all_eq_true.mp h t (exhaustive t)
  simp only [Bool.and_eq_true,decide_eq_true_eq] at c
  exact ⟨bytes_sound c.1.1,c.1.2,sep c.2⟩

def geometry (m : MachineData) (n : Nat) (rs : List NativeRustcVm.Region) : Bool :=
  rs.all fun r => if r.size = 0 then true else
    apart r.addr r.size (stackBelow m n) (n+8) &&
    Item.all.all fun t => apart r.addr r.size (rodataAddr t) t.bytes.length

theorem geometry_sound {m : MachineData} {n : Nat} {rs : List NativeRustcVm.Region}
    (h : geometry m n rs = true) :
    ApartFrom rs (stackBelow m n) (n+8) ∧ (∀ r ∈ rs, 0 < r.size → RodataApart r.addr r.size) := by
  have joint := fun r hr => List.all_eq_true.mp h r hr
  constructor
  · intro r hr pos
    have e := joint r hr
    simp only [Nat.ne_of_gt pos, ↓reduceIte,Bool.and_eq_true] at e
    exact sep e.1
  · intro r hr pos t
    have e := joint r hr
    simp only [Nat.ne_of_gt pos, ↓reduceIte,Bool.and_eq_true] at e
    exact sep (List.all_eq_true.mp e.2 t (exhaustive t))

def slots (m : MachineData) (n : Nat) (areas : List (BitVec 64 × Nat)) : Bool :=
  (["memcpy","memset"] : List Label).all (fun l =>
    bytes m.dmem (gotAddr l) (Int.toBytes 8 (Labels.label l).toBitVec.toInt) &&
    decide ((gotAddr l).toNat + 8 ≤ 2^64) &&
    apart (gotAddr l) 8 (rspOf m - BitVec.ofNat 64 n) (n+8) &&
    areas.all fun a => apart (gotAddr l) 8 a.1 a.2) &&
  apart (gotAddr "memcpy") 8 (gotAddr "memset") 8

theorem slots_sound {m : MachineData} {n : Nat} {areas : List (BitVec 64 × Nat)}
    (h : slots m n areas = true) : GotAt m n areas ["memcpy","memset"] := by
  unfold slots at h
  obtain ⟨all,disj⟩ := Bool.and_eq_true_iff.mp h
  constructor
  · intro l hl
    have c := List.all_eq_true.mp all l hl
    simp only [Bool.and_eq_true,decide_eq_true_eq] at c
    exact ⟨bytes_sound c.1.1.1,c.1.1.2,sep c.1.2,fun a ha => sep (List.all_eq_true.mp c.2 a ha)⟩
  · exact .cons (by simpa using sep disj) (List.pairwise_singleton _ _)

def check (m : MachineData) (a : NativeVm.Entry.Areas) (b : Array UInt8) (w : Array UInt64)
    (pub : Vector UInt64 4) : Bool :=
  let rs := entryRegions (ctxOf m) a b.toList.length w.toList.length
  let n := leanvmVerifyStack
  Check534.check m.dmem (ctxOf m) a b w pub && stack m n && constants m n &&
    geometry m n rs && slots m n (rs.map (fun r => (r.addr,r.size)) ++ rodataAreas)

theorem pre537 {m : MachineData} {a : NativeVm.Entry.Areas} {b : Array UInt8} {w : Array UInt64}
    {pub : Vector UInt64 4} (h : check m a b w pub = true) :
    LeanvmVerifyPre a b.toList w.toList pub m := by
  unfold check at h
  simp only [Bool.and_eq_true] at h
  obtain ⟨⟨⟨⟨entry,stk⟩,ro⟩,geo⟩,got⟩ := h
  obtain ⟨hs,hr⟩ := geometry_sound geo
  exact ⟨stack_sound stk,constants_sound ro,Check534.sound entry,hs,hr,slots_sound got⟩

#print axioms pre537
end NativeRustcVmX64.Platform537
