import NativeRustcVmX64.Arrays.EqKernel.Loop
import Elf.X64.Sym.Run
namespace NativeRustcX64.Sym.Cuts533
open NativeRustcVmX64.Arrays NativeRustcVmX64.Arrays.EqKernel
open NativeRustcVmX64.Vm.EqKernel NativeRustcVmX64.Field
set_option maxHeartbeats 32000000
set_option maxRecDepth 32768
def loopBlocks : List (List Directive × SState) :=
  [(b5,midS 112),(b6,regsS),(b7,regsS),(b8,midS 112),(b9,midS 112),
   (b10,storeS),(b11,regsS),(b12,frameS 0),(b14 ++ b15,midS 112)]

def width (r : Nat) := if r = 0 then 112 else if r = 1 ∨ r = 2 then 24 else 0
variable {blocks : List (List Directive × SState)}

def bounded (s : SState) : Bool :=
  s.mem.all fun w => decide (w.off + w.n ≤ width w.r)

def audit (p : List Directive × SState) : Bool :=
  (List.range (p.1.length + 1)).all fun i =>
    match exec (p.1.take i) p.2 with
    | none => false
    | some (s,_) => bounded s

theorem checked : loopBlocks.all audit = true := by decide +kernel

theorem every (checked : blocks.all (audit) = true) {ds : List Directive} {s : SState} (mem : (ds,s) ∈ blocks)
    (i : Nat) (hi : i ≤ ds.length) :
    ∃ t x, exec (ds.take i) s = some (t,x) ∧ bounded t = true := by
  have h := List.all_eq_true.mp (List.all_eq_true.mp checked (ds,s) mem) i
    (List.mem_range.mpr (Nat.lt_succ_of_le hi))
  change (match exec (ds.take i) s with
    | none => false
    | some (t,_) => bounded t) = true at h
  cases e : exec (ds.take i) s with
  | none => simp [e] at h
  | some z => exact ⟨z.1,z.2,rfl,by simpa [e] using h⟩

def stack (env : Env) (a : BitVec 64) : Prop :=
  ∃ (r : Nat) (b : BitVec 64) (n : Nat), env.regions[r]? = some (b,n) ∧
    b.toNat ≤ a.toNat ∧ a.toNat < b.toNat + width r

theorem covered {t : SState} {env : Env} {a : BitVec 64}
    (h : bounded t = true) (w : Written env t a) : stack env a := by
  obtain ⟨op,mem,b,n,region,lo,hi⟩ := w
  have ok := List.all_eq_true.mp h op mem
  have lim : op.off + op.n ≤ width op.r := of_decide_eq_true ok
  exact ⟨op.r,b,n,region,by omega,by omega⟩

def PrefixSound (blocks : List (List Directive × SState)) : Prop :=
  ∀ [Host] {env : Env} {ds : List Directive} {s : SState} {m : MachineData} {k i : Nat},
    (ds,s) ∈ blocks → i ≤ ds.length →
    (ds.take i).IsInfixAt Host.prog k →
    env.WF → Match env s m →
    (∀ t l, exec (ds.take i) s = some (t,.call l) →
      env.ret = (Host.addrOf (k + (ds.take i).length)).toBitVec) →
    ∃ t x, exec (ds.take i) s = some (t,x) ∧
      Eventually (step1 Host.exe) (fun st =>
        PcOk env x (Host.addrOf (k + (ds.take i).length)) st ∧
        SameOutside env.mem0 st.data.dmem (stack env)) ⟨m,Host.addrOf k⟩

theorem kraken (checked : blocks.all (audit) = true) : PrefixSound blocks := by
  intro host env ds s m k i mem hi place wf hm ret
  obtain ⟨t,x,hx,safe⟩ := every checked mem i hi
  refine ⟨t,x,hx,exec_then place hx wf ?_ hm ?_⟩
  · intro l eq
    subst x
    exact ret t l hx
  · intro st matched pc
    exact .done _ ⟨pc,fun a outside => matched.sameOutside wf a
      (fun w => outside (covered safe w))⟩


theorem loopPrefixes : PrefixSound loopBlocks := kraken checked
#eval loopBlocks.map (fun p => p.1.length)
#print axioms loopPrefixes
end NativeRustcX64.Sym.Cuts533

namespace NativeRustcVmX64.Arrays.EqKernel
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.EqKernel NativeVm.Model
  NativeRustcVmX64.Field

-- A cut after at most n pairs. The multiply call is covered by its upstream contract.
def Cuts : Prop :=
  ∀ [Host] {k : Nat}, Placed code k →
    Spec (Labels.label NativeRustcVmX64.Vm.EWMul.entryLabel) EWMulPre EWMulPost →
    ∀ {m0 : MachineData}, EqKernelPre m0 → 2 ^ np m0 ≤ len m0 →
    ∀ (n : Nat) {i j : Nat} {s : MachineState}, s.pc = Host.addrOf (k + b9Offset) →
    IInv m0 i j s.data →
    Eventually (step1 Host.exe) (fun u =>
      Changes m0 u.data eqKernelStack (out m0) (24 * len m0) ∧
      Kept m0.dmem u.data.dmem ∧
      ((u.pc = Host.addrOf (k + b9Offset) ∧ IInv m0 i (j+n) u.data) ∨
       (u.pc = Host.addrOf (k + b11Offset) ∧ RInv m0 i u.data))) s

theorem arbitraryCut : Cuts := by
  intro host k hp mul m0 pre sized n i j s pc inv
  induction n generalizing j s with
  | zero => exact .done _ ⟨inv.body.same,inv.body.kept,.inl ⟨pc,inv⟩⟩
  | succ n ih =>
    refine eventually_trans _ _ _ _ (pair hp mul pre sized pc inv) ?_
    intro u step
    rcases step with ⟨next,more⟩ | ⟨done,last⟩
    · have eq : j + (n+1) = j + 1 + n := by omega
      rw [eq]
      exact ih next more
    · exact .done _ ⟨last.body.same,last.body.kept,.inr ⟨done,last⟩⟩

#print axioms arbitraryCut
end NativeRustcVmX64.Arrays.EqKernel
