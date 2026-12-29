"""Specialize the pinned EqKernel proofs with exact loop counters and return checkpoints."""
from pathlib import Path

def edit(s,a,b):
    if s.count(a)!=1:
        raise ValueError(a)
    return s.replace(a,b)

root=Path("NativeRustcVmX64/Arrays")
def read(name):
    s=(root/(name+".lean")).read_text()
    return s[s.index("namespace NativeRustcVmX64.Arrays.EqKernel"):].replace("public section","section")

print("""import Loop533
import NativeRustcVmX64.Top.Assembly
import NativeRustcVmX64.Arrays.EqKernel
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384""")
s=read("EqKernel/Loop")
s=s[:s.index("theorem start (")]+s[s.index("theorem pair ("):]
s=s[:s.index("/-- Iterate over the pairs")]+s[s.index("private theorem finish ("):]
s=s.replace("theorem eval_cmp_ult ","theorem eval_cmp_ult537 ").replace("theorem pair ","theorem pair537 ").replace("theorem next ","theorem next537 ")
s=edit(s,"    Eventually (step1 Host.exe) (fun s' ↦\n      (s'.pc = Host.addrOf (k + b9Offset)", """    Eventually (step1 Host.exe) (fun v =>
      v.pc = Host.addrOf (k + b10Offset) ∧ B m0 v.data ∧
      Eventually (step1 Host.exe) (fun s' ↦
      (s'.pc = Host.addrOf (k + b9Offset)""")
s=edit(s,"(s'.pc = Host.addrOf (k + b11Offset) ∧ RInv m0 i s'.data)) s := by",
       "(j + 1 = 2 ^ i ∧ s'.pc = Host.addrOf (k + b11Offset) ∧ RInv m0 i s'.data)) v) s := by")
s=edit(s,"  refine exec_at (hb10 hp)", "  refine .done _ ⟨hpc10,bd10,?_⟩\n  refine exec_at (hb10 hp)")
s=edit(s,"Or.inr ⟨hFl (by simp; omega), round11","Or.inr ⟨hlast,hFl (by simp; omega), round11")
s=edit(s,"fun s' ↦ Post m0 s' ∨","fun s' ↦ (i + 1 = np m0 ∧ Post m0 s') ∨")
s=edit(s,"fun _ h ↦ Or.inl h","fun _ h ↦ Or.inl ⟨hlast,h⟩")
s=s.replace("/-- The guarded setup computes "+chr(96)+"min(|out| - 2^i, 2^i) = 2^i"+chr(96)+" and the two output offsets. -/","")
s=edit(s,"theorem pair537 ", """def partial537 (ds : List Directive) (s : SState) : Bool :=
  (List.range ds.length).all fun i =>
    match exec (ds.take i) s with
    | some (_, .call _) => false
    | _ => true

omit [Host] in
theorem interior537 :
    partial537 b9 (midS 112) = true ∧ partial537 b10 storeS = true := by decide +kernel

def local537 (ds : List Directive) (s : SState) (p : Nat) (m : MachineData) : Prop :=
  ∃ e : Env, e.WF ∧ e.mem0 = m.dmem ∧ Match e s m ∧
  ∀ i, i ≤ ds.length → ∃ t x, exec (ds.take i) s = some (t,x) ∧
    Eventually (step1 Host.exe) (fun u =>
      PcOk e x (Host.addrOf (p+(ds.take i).length)) u ∧
      SameOutside e.mem0 u.data.dmem (Cuts533.stack e)) ⟨m,Host.addrOf p⟩

theorem localCuts537 {ds : List Directive} {s : SState} {p : Nat} {m : MachineData}
    {e : Env} (mem : (ds,s) ∈ Cuts533.loopBlocks) (safe : partial537 ds s = true)
    (placed : ds.IsInfixAt Host.prog p) (wf : e.WF) (eq : e.mem0 = m.dmem)
    (matched : Match e s m)
    (ret : ∀ t l, exec ds s = some (t,.call l) →
      e.ret = (Host.addrOf (p+ds.length)).toBitVec) : local537 ds s p m := by
  refine ⟨e,wf,eq,matched,?_⟩
  intro i hi
  have sub : (ds.take i ++ ds.drop i).IsInfixAt Host.prog p := by
    rw [List.take_append_drop]; exact placed
  refine Cuts533.loopPrefixes mem hi sub.append.1 wf matched ?_
  intro t l hx
  rcases Nat.eq_or_lt_of_le hi with h | h
  · rw [List.take_of_length_le (Nat.le_of_eq h.symm)] at hx ⊢
    exact ret t l hx
  · have no := List.all_eq_true.mp safe i (List.mem_range.mpr h)
    simp [hx] at no

theorem pair537 """)
s=edit(s,"v.pc = Host.addrOf (k + b10Offset) ∧ B m0 v.data ∧", """v.pc = Host.addrOf (k + b10Offset) ∧ B m0 v.data ∧
      local537 b9 (midS 112) (k+b9Offset) s.data ∧ local537 b10 storeS (k+b10Offset) v.data ∧""")
s=edit(s,"⟨hpc10,bd10,?_⟩","""⟨hpc10,bd10,
    localCuts537 (by simp [Cuts533.loopBlocks]) interior537.1 (hb9 hp) hwf9 rfl hI.body.mid_match
      (fun _ _ _ => rfl),
    localCuts537 (by simp [Cuts533.loopBlocks]) interior537.2 (hb10 hp) hwf10 rfl hm10
      (by intro t l hx; rw [run_b10] at hx; cases hx),?_⟩""")
print(s)
print("""
namespace NativeRustcVmX64.Arrays.EqKernel
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.EqKernel NativeVm.Model NativeRustcVmX64.Field
set_option linter.concreteInstances false
variable [Host] {k : Nat}

def pairs537 (k : Nat) (m : MachineData) (i : Nat) (q : MachineState → Prop) :
    Nat → Nat → MachineState → Prop
  | 0, j, s => j = 2^i ∧ s.pc = Host.addrOf (k+b11Offset) ∧ RInv m i s.data ∧ q s
  | n+1, j, s => s.pc = Host.addrOf (k+b9Offset) ∧ IInv m i j s.data ∧
    Eventually (step1 Host.exe) (fun v => v.pc = Host.addrOf (k+b10Offset) ∧ B m v.data ∧
      local537 b9 (midS 112) (k+b9Offset) s.data ∧ local537 b10 storeS (k+b10Offset) v.data ∧
      Eventually (step1 Host.exe) (pairs537 k m i q n (j+1)) v) s

theorem fill537 (hp : Placed code k)
    (mul : Spec (Labels.label NativeRustcVmX64.Vm.EWMul.entryLabel) EWMulPre EWMulPost)
    {m : MachineData} (pre : EqKernelPre m) (sz : 2^np m ≤ len m) {i : Nat}
    (q : MachineState → Prop)
    (cont : ∀ u : MachineState, u.pc = Host.addrOf (k+b11Offset) → RInv m i u.data → q u)
    (n : Nat) {j : Nat} {s : MachineState} (eq : j+n = 2^i)
    (pc : s.pc = Host.addrOf (k+b9Offset)) (inv : IInv m i j s.data) :
    pairs537 k m i q n j s := by
  induction n generalizing j s with
  | zero => have := inv.jlt; omega
  | succ n ih =>
    rw [pairs537]
    refine ⟨pc,inv,Eventually.mono (pair537 hp mul pre sz pc inv) ?_⟩
    rintro v ⟨p,b,c9,c10,h⟩
    refine ⟨p,b,c9,c10,Eventually.mono h ?_⟩
    intro w hw
    rcases hw with ⟨p',more⟩ | ⟨last,p',done⟩
    · exact ih (by omega) p' more
    · have z : n = 0 := by omega
      subst n
      rw [pairs537]
      exact ⟨last,p',done,cont w p' done⟩

def rounds537 (k : Nat) (m : MachineData) : Nat → Nat → MachineState → Prop
  | 0, i, s => i = np m ∧ Post m s
  | n+1, i, s => s.pc = Host.addrOf (k+b6Offset) ∧ OInv m i s.data ∧
    Eventually (step1 Host.exe) (pairs537 k m i
      (fun v => Eventually (step1 Host.exe) (rounds537 k m n (i+1)) v) (2^i) 0) s

theorem allRounds537 (hp : Placed code k)
    (mul : Spec (Labels.label NativeRustcVmX64.Vm.EWMul.entryLabel) EWMulPre EWMulPost)
    {m : MachineData} (pre : EqKernelPre m) (sz : 2^np m ≤ len m)
    (n : Nat) {i : Nat} {s : MachineState} (eq : i+n = np m)
    (pc : s.pc = Host.addrOf (k+b6Offset)) (inv : OInv m i s.data) :
    rounds537 k m n i s := by
  induction n generalizing i s with
  | zero => have := inv.lt; omega
  | succ n ih =>
    rw [rounds537]
    refine ⟨pc,inv,Eventually.mono (start hp pre sz pc inv) ?_⟩
    rintro v ⟨p,b⟩
    refine fill537 hp mul pre sz _ ?_ _ (by omega) p b
    intro w pw rwInv
    refine Eventually.mono (next537 hp pre sz pw rwInv) ?_
    intro u hu
    rcases hu with ⟨last,done⟩ | ⟨p',more⟩
    · have z : n = 0 := by omega
      subst n
      rw [rounds537]
      exact ⟨last,done⟩
    · exact ih (by omega) p' more
end NativeRustcVmX64.Arrays.EqKernel
""")

t=read("EqKernel")
t=t[:t.index("  refine Sym.loop")]
t=edit(t,"theorem eqKernel_spec ","theorem kernel537 ")
t=edit(t,"Spec (Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel) EqKernelPre EqKernelPost","""∀ m, EqKernelPre m → Eventually (step1 Host.exe)
      (if 2^np m ≤ len m then (if np m = 0 then Post m else rounds537 k m (np m) 0)
       else Post m) ⟨m, Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel⟩""")
t=edit(t,"  · refine exec_at (hb1 hp)", "  · rw [ite_eq_right hle]\n    refine exec_at (hb1 hp)")
t=edit(t,"  have hpc1 := (hT", "  rw [ite_eq_left hle]\n  have hpc1 := (hT")
t=edit(t,"  · have e2 := regs_eq_of", "  · rw [ite_eq_left hz]\n    have e2 := regs_eq_of")
t=edit(t,"  refine exec_at (hb3 hp)", "  rw [ite_eq_right hz]\n  refine exec_at (hb3 hp)")
print(t)
print("""  exact .done _ (allRounds537 hp hmul hpre' hle (np m0) (by omega) (hpc3.trans (lbl_5 hp)) hI0)
end

open NativeRustcVmX64.Placement VmAsm.Statement.X64
theorem loop537 [Host] (hp : AllPlaced) :
    ∃ k, Placed code k ∧ ∀ m, EqKernelPre m → Eventually (step1 Host.exe)
      (if 2^np m ≤ len m then (if np m = 0 then Post m else rounds537 k m (np m) 0)
       else Post m) ⟨m, Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel⟩ :=
  ⟨_,placed_EqKernel hp,kernel537 (placed_EqKernel hp) (Assembly.ewMul hp)⟩

#print axioms localCuts537
#print axioms pair537
#print axioms next537
#print axioms fill537
#print axioms allRounds537
#print axioms kernel537
#print axioms loop537
end NativeRustcVmX64.Arrays.EqKernel""")
