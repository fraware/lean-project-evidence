import Bridge.NativeVm.Entry
namespace NativeVm.Entry.Check534
open NativeRustcVm (wordView Apart)
open NativeVm.Transcript (wd Fits Disj)
set_option linter.unnecessarySimpa false
set_option maxHeartbeats 6000000

local instance (a : UInt64) (n : Nat) : Decidable (Fits a n) := by unfold Fits; infer_instance
local instance (a b : UInt64) (n m : Nat) : Decidable (Disj a n b m) := by unfold Disj; infer_instance
local instance (a b : BitVec 64) (n m : Nat) : Decidable (Apart a n b m) := by unfold Apart; infer_instance

def check (m : Mem 64) (ctx : UInt64) (a : Areas) (b : Array UInt8)
    (w : Array UInt64) (pub : Vector UInt64 4) : Bool := by

  exact
    ((List.finRange ctxWords).all fun i => decide ((wordView m (wd ctx i)).isSome = true)) &&
    decide (wordView m (wd ctx 0) = some a.proof) &&
    decide (wordView m (wd ctx 1) = some b.size.toUInt64) &&
    decide (wordView m (wd ctx 2) = some a.program) &&
    decide (wordView m (wd ctx 3) = some w.size.toUInt64) &&
    ((List.finRange 4).all fun i => decide (wordView m (wd ctx (4+i.val)) = some pub[i.val])) &&
    decide (wordView m (wd ctx 8) = some a.work) &&
    decide (wordView m (wd ctx 9) = some a.workCount) &&
    decide (b.size < 2 ^ 64) &&
    decide (w.size < 2 ^ 64) &&
    decide (Fits ctx ctxWords) &&
    decide (ctx.toNat % 8 = 0) &&
    decide (ctx ≠ 0) &&
    ((List.finRange b.size).all fun i => decide (m.get? (a.proof.toBitVec + BitVec.ofNat 64 i.val) = some b[i.val])) &&
    ((List.finRange w.size).all fun i => decide (wordView m (wd a.program i.val) = some w[i.val])) &&
    ((List.finRange a.workCount.toNat).all fun i => decide ((wordView m (wd a.work i)).isSome = true)) &&
    decide (a.proof.toNat + b.size < 2 ^ 64) &&
    decide (Fits a.program w.size) &&
    decide (Fits a.work a.workCount.toNat) &&
    decide (0 < b.size → Apart ctx.toBitVec (8 * ctxWords) a.proof.toBitVec b.size) &&
    decide (0 < w.size → Disj ctx ctxWords a.program w.size) &&
    decide (0 < a.workCount.toNat → Disj ctx ctxWords a.work a.workCount.toNat) &&
    decide (0 < b.size → 0 < a.workCount.toNat → Apart a.proof.toBitVec b.size a.work.toBitVec (8 * a.workCount.toNat)) &&
    decide (0 < w.size → 0 < a.workCount.toNat → Disj a.program w.size a.work a.workCount.toNat)

theorem sound {m : Mem 64} {ctx : UInt64} {a : Areas} {b : Array UInt8}
    {w : Array UInt64} {pub : Vector UInt64 4} (ok : check m ctx a b w pub = true) :
    EntryPre m ctx a b.toList w.toList pub := by
  simp only [check, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq, and_assoc] at ok
  obtain ⟨h0,h1,h2,h3,h4,h5,h6,h7,h8,h9,h10,h11,h12,h13,h14,h15,h16,h17,h18,h19,h20,h21,h22,h23⟩ := ok
  refine ⟨⟨?_,?_,?_,?_,?_,?_,?_,?_,?_,?_,?_,?_,?_⟩,?_,?_,?_,?_,?_,?_,?_,?_,?_,?_,?_⟩
  · intro j hj
    have bound : j < ctxWords := by simpa using hj
    simpa only [Array.getElem_toList] using h0 ⟨j,bound⟩ (by simp)
  · simpa only [Array.length_toList] using h1
  · simpa only [Array.length_toList] using h2
  · simpa only [Array.length_toList] using h3
  · simpa only [Array.length_toList] using h4
  · intro j hj
    have bound : j < 4 := by simpa using hj
    simpa only [Array.getElem_toList] using h5 ⟨j,bound⟩ (by simp)
  · simpa only [Array.length_toList] using h6
  · simpa only [Array.length_toList] using h7
  · simpa only [Array.length_toList] using h8
  · simpa only [Array.length_toList] using h9
  · simpa only [Array.length_toList] using h10
  · simpa only [Array.length_toList] using h11
  · simpa only [Array.length_toList] using h12
  · intro j hj
    have bound : j < b.size := by simpa using hj
    simpa only [Array.getElem_toList] using h13 ⟨j,bound⟩ (by simp)
  · intro j hj
    have bound : j < w.size := by simpa using hj
    simpa only [Array.getElem_toList] using h14 ⟨j,bound⟩ (by simp)
  · intro j hj
    have bound : j < a.workCount.toNat := by simpa using hj
    simpa only [Array.getElem_toList] using h15 ⟨j,bound⟩ (by simp)
  · simpa only [Array.length_toList] using h16
  · simpa only [Array.length_toList] using h17
  · simpa only [Array.length_toList] using h18
  · simpa only [Array.length_toList] using h19
  · simpa only [Array.length_toList] using h20
  · simpa only [Array.length_toList] using h21
  · simpa only [Array.length_toList] using h22
  · simpa only [Array.length_toList] using h23

#print axioms sound
end NativeVm.Entry.Check534
