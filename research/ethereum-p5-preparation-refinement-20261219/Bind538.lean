import Loop537
namespace NativeRustcVmX64.Arrays.EqKernel
open NativeRustcX64 NativeRustcVmX64.Vm.EqKernel VmAsm.Statement.X64
set_option linter.concreteInstances false
set_option maxHeartbeats 8000000
set_option maxRecDepth 16384
variable [Host] {k : Nat} {m : MachineData} {u : MachineState}

theorem pairsMap538 {p q : MachineState → Prop} {i j n : Nat}
    (h : pairs537 k m i p n j u) (f : ∀ s, p s → q s) : pairs537 k m i q n j u := by
  induction n generalizing j u with
  | zero =>
    rw [pairs537] at h ⊢
    exact ⟨h.1,h.2.1,h.2.2.1,f _ h.2.2.2⟩
  | succ n ih =>
    rw [pairs537] at h ⊢
    refine ⟨h.1,h.2.1,Eventually.mono h.2.2 ?_⟩
    rintro v ⟨pc,b,c9,c10,next⟩
    exact ⟨pc,b,c9,c10,Eventually.mono next fun _ r => ih r⟩

theorem pairsEnd538 {q : MachineState → Prop} {i j n : Nat}
    (h : pairs537 k m i q n j u) : Eventually (step1 Host.exe) q u := by
  induction n generalizing j u with
  | zero => rw [pairs537] at h; exact .done _ h.2.2.2
  | succ n ih =>
    rw [pairs537] at h
    exact Eventually.bind h.2.2 fun _ v =>
      Eventually.bind v.2.2.2.2 fun _ w => ih w

-- Only the terminal case consumes the caller continuation.
def threaded538 (k : Nat) (m : MachineData) (q : MachineState → Prop) :
    Nat → Nat → MachineState → Prop
  | 0,i,s => i = np m ∧ Post m s ∧ Eventually (step1 Host.exe) q s
  | n+1,i,s => s.pc = Host.addrOf (k+b6Offset) ∧ OInv m i s.data ∧
    Eventually (step1 Host.exe) (pairs537 k m i
      (fun v => Eventually (step1 Host.exe) (threaded538 k m q n (i+1)) v) (2^i) 0) s

theorem thread538 {q : MachineState → Prop} {n i : Nat}
    (h : rounds537 k m n i u)
    (f : ∀ s, Post m s → Eventually (step1 Host.exe) q s) :
    threaded538 k m q n i u := by
  induction n generalizing i u with
  | zero =>
    rw [rounds537] at h
    rw [threaded538]
    exact ⟨h.1,h.2,f _ h.2⟩
  | succ n ih =>
    rw [rounds537] at h
    rw [threaded538]
    refine ⟨h.1,h.2.1,Eventually.mono h.2.2 fun _ r => pairsMap538 r ?_⟩
    exact fun _ next => Eventually.mono next fun _ v => ih v

theorem return538 {q : MachineState → Prop} {n i : Nat}
    (h : threaded538 k m q n i u) : Eventually (step1 Host.exe) q u := by
  induction n generalizing i u with
  | zero => rw [threaded538] at h; exact h.2.2
  | succ n ih =>
    rw [threaded538] at h
    exact Eventually.bind h.2.2 fun _ v =>
      Eventually.bind (pairsEnd538 v) fun _ next => Eventually.bind next fun _ r => ih r

theorem bind538 (hp : AllPlaced) (pre : EqKernelPre m) {q : MachineState → Prop}
    (f : ∀ s, Post m s → Eventually (step1 Host.exe) q s) :
    Eventually (step1 Host.exe) q ⟨m,Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel⟩ := by
  obtain ⟨_,_,path⟩ := loop537 hp
  have h := path m pre
  split at h
  · split at h
    · exact Eventually.bind h f
    · exact Eventually.bind h fun _ v => return538 (thread538 v f)
  · exact Eventually.bind h f

theorem kernelSpec538 (hp : AllPlaced) :
    Spec (Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel) EqKernelPre EqKernelPost :=
  fun _ pre => bind538 hp pre fun _ post => .done _ post

#print axioms pairsMap538
#print axioms pairsEnd538
#print axioms thread538
#print axioms return538
#print axioms bind538
#print axioms kernelSpec538
end NativeRustcVmX64.Arrays.EqKernel
