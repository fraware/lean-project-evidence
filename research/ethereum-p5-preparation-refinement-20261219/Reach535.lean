import NativeRustcVmX64.Top.Verify
import Route534

-- Adapt the frame construction of upstream Verify.stageA through the first call.
namespace NativeRustcVmX64.Top.Verify
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.Verify NativeRustcVmX64.Transcript
open NativeRustcVm.Transcript NativeRustcVmX64.Top NativeVm.Model
open NativeRustcX64.Sym.Route534
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192
-- Placement and labels are relative to the supplied executable. Different
-- relocations must be allowed in the same development, as in Verify.stageA.
section
set_option linter.concreteInstances false
variable [Host] {k : Nat}

def initial535 (m : MachineData) (k : Nat) :=
  frameEnv m m 1056 [(reg m .rdi, 32)] (fun _ ↦ 0)
    (Host.addrOf (k + b0Offset + b0.length)).toBitVec

def seedCut535 (m : MachineData) (k : Nat) (u : MachineState) :=
  Match (initial535 m k) (after b0 entryS) u.data ∧
    PcOk (initial535 m k) (.call NativeRustcVmX64.Vm.Seed.entryLabel)
      (Host.addrOf (k + b0Offset + b0.length)) u

theorem construct535 (hp : Placed code k)
    {a : NativeRustcVm.Region} {bytes : List UInt8} {m0 : MachineData}
    (hpre : VerifyPre a bytes m0) :
    Route (P533.stack 1056 (initial535 m0 k)) (seedCut535 m0 k)
      ⟨m0,Host.addrOf (k + b0Offset)⟩ := by
  obtain ⟨hst, _, hhdr, _, _, _, _, _, _, _, ⟨hpM, hpN⟩, _, _, _, hdis', _, _⟩ := hpre
  dsimp only at hpM hpN
  have hS := verifyStack_eq
  have hhdr' : 5 ≤ (reg m0 .rsi).toNat := hhdr
  have hn : 18720 ≤ (rspOf m0).toNat := by have := hst.1; omega
  have hfnw := frame_noWrap (F := 1056) hst (by omega)
  have hBn' : (stackBelow m0 1056).toNat = sb m0 + 17664 := by
    rw [← sb_eq, stackBelow_toNat hn, stackBelow_toNat (by omega)]
    omega
  have hpN' : (reg m0 .rdi).toNat + 8 * (reg m0 .rsi).toNat ≤ 2 ^ 64 := hpN
  simp only [NativeRustcVm.disjoint_cons_iff, List.forall_mem_cons, List.mem_nil_iff,
    false_implies, implies_true, NativeRustcVm.disjoint_nil, and_true, NativeRustcVm.Apart, stackR,
    hS, sb_eq] at hdis'
  obtain ⟨⟨-, hSp⟩, -⟩ := hdis'
  have hpM32 : NativeRustcVm.Mapped m0.dmem (reg m0 .rdi) 32 := fun i hi ↦ hpM i (by omega)
  have hwf : (initial535 m0 k).WF :=
    frame_wf ⟨frame_mapped hst (by omega), hfnw⟩
      (fun x hx ↦ by
        rw [List.mem_singleton] at hx
        subst hx
        exact ⟨hpM32, by unfold NativeRustcVm.NoWrap; dsimp only; omega⟩)
      (List.pairwise_pair.mpr (by unfold NativeRustcVm.Apart; dsimp only; rw [hBn']; omega))
  have hm : Match (initial535 m0 k) entryS m0 :=
    match_ofMachine ⟨rfl, rfl, trivial⟩ ⟨match_rsp, known_ptr (i := 1) rfl rfl, trivial⟩
      trivial trivial trivial
  refine Route.block (ds := b0) (i := b0.length) (.inl ⟨by unfold P533.group0; exact .head _,fun _ h => h⟩)
    (Nat.le_refl _) ?_ hwf hm (fun _ _ => rfl) ?_ ?_
  · rw [List.take_length]
    exact b0_in_code.trans hp.1 (List.cons_ne_nil _ _)
  · intro _ _ _
    rw [List.take_length]
    rfl
  · intro t x hx u matched pc
    rw [List.take_length,exit_b0] at hx
    cases hx
    rw [List.take_length] at pc
    exact .stop ⟨matched,pc⟩

theorem reachesSeed535 (hp : Placed code k)
    {a : NativeRustcVm.Region} {bytes : List UInt8} {m : MachineData}
    (pre : VerifyPre a bytes m) :
    Eventually (step1 Host.exe) (fun u => seedCut535 m k u ∧
      SameOutside m.dmem u.data.dmem (P533.stack 1056 (initial535 m k)))
      ⟨m,Host.addrOf (k + b0Offset)⟩ :=
  execution (construct535 hp pre) (fun _ _ => rfl)

#print axioms construct535
#print axioms reachesSeed535
end
end NativeRustcVmX64.Top.Verify
