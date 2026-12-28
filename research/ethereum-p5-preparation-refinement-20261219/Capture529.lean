import Ledger529
namespace Capture529
abbrev ApartN (p n q m : Nat) := p + n ≤ q ∨ q + m ≤ p
abbrev Good (ctx proof bytes program cap scratch count : Nat) :=
  ctx ≠ 0 ∧ ctx % 8 = 0 ∧ ctx + 80 < 2^64 ∧ proof + bytes < 2^64 ∧
  program + 8*cap < 2^64 ∧ scratch + 8*count < 2^64 ∧
  ApartN ctx 80 proof bytes ∧ ApartN ctx 80 program (8*cap) ∧
  ApartN ctx 80 scratch (8*count) ∧ ApartN proof bytes program (8*cap) ∧
  ApartN proof bytes scratch (8*count) ∧ ApartN program (8*cap) scratch (8*count)


def octets (x : UInt64) : List UInt8 :=
  [(x.toNat / 1).toUInt8,
   (x.toNat / 256).toUInt8,
   (x.toNat / 65536).toUInt8,
   (x.toNat / 16777216).toUInt8,
   (x.toNat / 4294967296).toUInt8,
   (x.toNat / 1099511627776).toUInt8,
   (x.toNat / 281474976710656).toUInt8,
   (x.toNat / 72057594037927936).toUInt8]



theorem call0 :
    Good 140736836135192 140736821482624 189840 140737182171136 1150976 140736818840064 100196 ∧
    1021460 ≤ 1150976 ∧
    ([140736821482624, 189840, 140737182171136, 1021460, 11575549540935370687, 574684532678870666, 16114407778594842624, 18354477248759561101, 140736818840064, 100196] : List UInt64).flatMap octets = [128, 84, 64, 216, 255, 127, 0, 0, 144, 229, 2, 0, 0, 0, 0, 0, 0, 0, 192, 237, 255, 127, 0, 0, 20, 150, 15, 0, 0, 0, 0, 0, 191, 135, 99, 67, 250, 156, 164, 160, 138, 70, 60, 164, 137, 176, 249, 7, 0, 232, 239, 48, 127, 224, 161, 223, 141, 123, 77, 194, 207, 51, 184, 254, 0, 2, 24, 216, 255, 127, 0, 0, 100, 135, 1, 0, 0, 0, 0, 0] ∧
    140736836135192 + 24 = 140736836135192 + 8*3 ∧
    140736836135192 + 16 = 140736836135192 + 8*2 ∧
    1021460 = 1021460 ∧ 1021460 = 1021460 ∧
    140737182171136 = 140737182171136 ∧ 140737182171136 = 140737182171136 := by
  decide +kernel
#print axioms call0

theorem call1 :
    Good 140736836135192 140736821482624 189840 140737182171136 1150976 140736821738048 100196 ∧
    1021460 ≤ 1150976 ∧
    ([140736821482624, 189840, 140737182171136, 1021460, 11575549540935370687, 574684532678870666, 16114407778594842624, 18354477248759561101, 140736821738048, 100196] : List UInt64).flatMap octets = [128, 84, 64, 216, 255, 127, 0, 0, 144, 229, 2, 0, 0, 0, 0, 0, 0, 0, 192, 237, 255, 127, 0, 0, 20, 150, 15, 0, 0, 0, 0, 0, 191, 135, 99, 67, 250, 156, 164, 160, 138, 70, 60, 164, 137, 176, 249, 7, 0, 232, 239, 48, 127, 224, 161, 223, 141, 123, 77, 194, 207, 51, 184, 254, 64, 58, 68, 216, 255, 127, 0, 0, 100, 135, 1, 0, 0, 0, 0, 0] ∧
    140736836135192 + 24 = 140736836135192 + 8*3 ∧
    140736836135192 + 16 = 140736836135192 + 8*2 ∧
    1021460 = 1021460 ∧ 1021460 = 1021460 ∧
    140737182171136 = 140737182171136 ∧ 140737182171136 = 140737182171136 := by
  decide +kernel
#print axioms call1
end Capture529

namespace Trace529
open Translate529 P521 Visibility528
def value : Nat → Nat
  | 0 => 3
  | 1 => 1
  | _ => 0
def acts : List Action := [⟨1, 5, 0, .load⟩,
  ⟨2, 5, 0, .load⟩,
  ⟨3, 5, 0, .load⟩,
  ⟨4, 5, 0, .load⟩,
  ⟨5, 5, 0, .claim⟩,
  ⟨8, 5, 1, .publish⟩,
  ⟨9, 5, 2, .load⟩,
  ⟨26, 6, 2, .load⟩,
  ⟨27, 6, 2, .load⟩,
  ⟨28, 6, 2, .load⟩]

def pub : Action := ⟨8, 5, 1, .publish⟩
def reader : Action := ⟨27, 6, 2, .load⟩
def slot : Access := ⟨5, 7, 140737340921448⟩
def useSite : Access := ⟨6, 30, 140737340921448⟩
def events := acts.map (emit value)
theorem ranked : Ranked acts value := by
  constructor <;> decide +kernel

theorem ordered :
    rf (emit value pub) (emit value reader) ∧
    (∀ z ∈ events, rf z (emit value reader) → z = emit value pub) ∧
    PayloadHB events slot useSite := by
  have hw : emit value pub ∈ events := by decide +kernel
  have hr : emit value reader ∈ events := by decide +kernel
  have direct : rf (emit value pub) (emit value reader) := ⟨rfl,rfl,rfl⟩
  have ok : valid events = true := (Visibility528.projection (translate ranked)).1
  have sync : sw (emit value pub) (emit value reader) := ⟨rfl,rfl,rfl,by decide +kernel⟩
  refine ⟨direct,fun _ hz h => uniqueRF ok hz hw h direct,
    emit value pub,hw,emit value reader,hr,⟨rfl,by decide +kernel⟩,
    HB.sync hw hr sync,⟨rfl,by decide +kernel⟩⟩

def partialSlot : List Nat := [0, 0, 1021460, 1]
def filledSlot : List Nat := [1150976, 140737182171136, 1021460, 1]
def completed : List Nat := [1150976, 140737182171136, 1021460, 0]
def allocated : List Nat := [1150976, 140737182171136, 1021460]
def coldHeader : List Nat := [140736821482624, 189840, 140737182171136, 1021460, 11575549540935370687, 574684532678870666, 16114407778594842624, 18354477248759561101, 140736818840064, 100196]
def warmHeader : List Nat := [140736821482624, 189840, 140737182171136, 1021460, 11575549540935370687, 574684532678870666, 16114407778594842624, 18354477248759561101, 140736821738048, 100196]

theorem descriptor :
    slot.slot = useSite.slot ∧
    allocated.take 2 ++ partialSlot.drop 2 = filledSlot ∧
    filledSlot[3]? = some 1 ∧ filledSlot.set 3 0 = completed ∧
    completed.take 3 = allocated ∧
    completed[1]? = some 140737182171136 ∧
    (completed.drop 1).take 2 = (coldHeader.drop 2).take 2 ∧
    (completed.drop 1).take 2 = (warmHeader.drop 2).take 2 ∧
    (coldHeader.drop 2).take 2 = [140737182171136, 1021460] ∧
    (warmHeader.drop 2).take 2 = [140737182171136, 1021460] := by
  decide +kernel

#print axioms descriptor
#print axioms ranked
#print axioms ordered
end Trace529
