import Release538

namespace NativeRustcVmX64.VmVerifier
open Engine535 Mir534 Operational533 Storage533
set_option maxHeartbeats 32000000
set_option maxRecDepth 20000

private def scenario538 : Schedule := lower (generate Engine535.demo 12)
private def repeated538 : Schedule := fun _ => ⟨1,.swap 0,0⟩
private def sample538 (addr : Nat) (effects : List Effect) : Option (Nat × Nat × List UInt64) := do
  let input : Input538 := ⟨⟨Borrow532.empty,fun _ _ => none⟩,addr,7,effects⟩
  let (r,b) ← run538 scenario538 11 input [0,42]
  return (r,b.writer,(read538 b addr 2).toList)

theorem controls538 :
    unique538 scenario538 10 = none ∧
    unique538 scenario538 11 = some 10 ∧
    unique538 repeated538 2 = none ∧
    sample538 4096 [] = some (10,2,[0,42]) ∧
    sample538 4097 [] = none ∧
    sample538 4096 [.life (.finish 0 7)] = none ∧
    sample538 4096 [.write 0 4096 0 99] = none := by decide +kernel

#print axioms controls538
end NativeRustcVmX64.VmVerifier
