import Simulation

namespace P59
open NativeVm.Model

-- Explicit six-way contract shared with the Rust two-word harness.
def payload (a b : UInt64) : List UInt64 :=
  if a = 0 then
    if b = 0 then [0] else [1, b, 1, 1]
  else if b = 0 then [1, a, 1, 0]
  else if a = b then [1, a, 2, 65536]
  else if a < b then [2, a, 1, 0, b, 1, 1]
  else [2, b, 1, 1, a, 1, 0]

theorem members (a b : UInt64) :
    blockMembers [a,b] =
      (if a = 0 then
        if b = 0 then [] else [(b,[1])]
      else if b = 0 then [(a,[0])]
      else if a = b then [(a,[0,1])]
      else if a < b then [(a,[0]), (b,[1])]
      else [(b,[1]), (a,[0])]) := by
  have z : [a,b].zipIdx = [(a,0), (b,1)] := by rfl
  by_cases ha : a = 0
  · by_cases hb : b = 0
    · simp [blockMembers, ha, hb]
    · simp [blockMembers, ha, hb, Ne.symm hb, List.eraseDups_cons]
  by_cases hb : b = 0
  · simp [blockMembers, ha, hb, Ne.symm ha, List.eraseDups_cons]
  by_cases he : a = b
  · simp [blockMembers, he, hb, List.eraseDups_cons]
  by_cases hl : a < b
  · simp [blockMembers, z, ha, hb, he, Ne.symm he, hl, (show a ≤ b from UInt64.le_iff_toNat_le.mpr (Nat.le_of_lt (UInt64.lt_iff_toNat_lt.mp hl))), List.eraseDups_cons]
  · have hn : ¬ a ≤ b := fun h => he (UInt64.le_antisymm h (UInt64.not_lt.mp hl))
    simp [blockMembers, z, ha, hb, he, Ne.symm he, hl, hn, List.eraseDups_cons]

theorem serialization (a b : UInt64) : blockWords [a,b] = payload a b := by
  unfold blockWords
  rw [members]
  unfold payload
  have c1 : chunksOf packedPositions [0] = [[0]] := by simp [packedPositions, chunksOf]
  have c2 : chunksOf packedPositions [1] = [[1]] := by simp [packedPositions, chunksOf]
  have c3 : chunksOf packedPositions [0,1] = [[0,1]] := by simp [packedPositions, chunksOf]
  split_ifs <;> simp only [List.length_cons, List.length_nil, List.flatMap_cons,
    List.flatMap_nil, c1, c2, c3, List.map_cons, List.map_nil, List.append_nil,
    List.cons_append, List.nil_append] <;> rfl

theorem two_words (a b : UInt64) :
    prepare [a,b] = (fiatShamirIv #[a,b]).toList ++ 2 :: payload a b := by
  have chunks : chunksOf (2 ^ blockLog) [a,b] = [[a,b]] := by
    simp [blockLog, chunksOf]
  unfold prepare
  rw [chunks, List.flatMap_cons, List.flatMap_nil, List.append_nil, serialization]
  rfl

theorem transfer (a b : UInt64) (out : List UInt64) :
    P58.Returns [a,b] out ↔
      out = (fiatShamirIv #[a,b]).toList ++ 2 :: payload a b := by
  rw [P58.execution _ _ (by simp), two_words]

#print axioms members
#print axioms serialization
#print axioms two_words
#print axioms transfer
end P59
