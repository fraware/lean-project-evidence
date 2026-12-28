import NativeRustcVmX64.Top.Verify.Exec
import NativeRustcVmX64.Top.VerifyExecution.Exec
import NativeRustcVmX64.Top.Seed.Exec
import Elf.X64.Sym.Run
namespace NativeRustcX64.Sym.P533
set_option maxHeartbeats 32000000
set_option maxRecDepth 32768
open NativeRustcVmX64.Vm.Verify NativeRustcVmX64.Top.Verify in
def group0 : List (List Directive × SState) :=
  [(b0, entryS),
   (b1, copyS),
   (b2, bodyS),
   (b3, bodyS)]

open NativeRustcVmX64.Vm.VerifyExecution NativeRustcVmX64.Top.VerifyExecution in
def group1 : List (List Directive × SState) :=
  [(b0, entryS),
   (b1, bodyS),
   (b2, workS),
   (b3, bodyS),
   (b4, workS),
   (b5, bodyS),
   (b6, workS),
   (b7, bodyS),
   (b8, workS),
   (b9, bodyS),
   (b10, workS),
   (b11, bodyS),
   (b12, workS),
   (b13, bodyS),
   (b14, workS),
   (b15, bodyS),
   (b16, workS),
   (b17, workS),
   (b18, (bodyAt 8)),
   (b19, workS),
   (b20, (bodyAt 24)),
   (b21, workS),
   (b22, workS),
   (b23, workS),
   (b24, bodyS),
   (b25, bodyS)]

open NativeRustcVmX64.Vm.Seed NativeRustcVmX64.Top.Seed in
def group2 : List (List Directive × SState) :=
  [(b0, entryS),
   (b1, pubS),
   (b2, (gotS "memcpy")),
   (b3, bodyS)]
variable {cap : Nat} {blocks : List (List Directive × SState)}

def bounded (cap : Nat) (s : SState) : Bool :=
  s.mem.all fun w => w.r == 0 && decide (w.off + w.n ≤ cap)

def audit (cap : Nat) (p : List Directive × SState) : Bool :=
  (List.range (p.1.length + 1)).all fun i =>
    match exec (p.1.take i) p.2 with
    | none => false
    | some (s,_) => bounded cap s

theorem check0 : group0.all (audit 1056) = true := by decide +kernel
theorem check1 : group1.all (audit 128) = true := by decide +kernel
theorem check2 : group2.all (audit 224) = true := by decide +kernel

theorem every (checked : blocks.all (audit cap) = true) {ds : List Directive} {s : SState} (mem : (ds,s) ∈ blocks)
    (i : Nat) (hi : i ≤ ds.length) :
    ∃ t x, exec (ds.take i) s = some (t,x) ∧ bounded cap t = true := by
  have h := List.all_eq_true.mp (List.all_eq_true.mp checked (ds,s) mem) i
    (List.mem_range.mpr (Nat.lt_succ_of_le hi))
  change (match exec (ds.take i) s with
    | none => false
    | some (t,_) => bounded cap t) = true at h
  cases e : exec (ds.take i) s with
  | none => simp [e] at h
  | some z => exact ⟨z.1,z.2,rfl,by simpa [e] using h⟩

def stack (cap : Nat) (env : Env) (a : BitVec 64) : Prop :=
  ∃ (b : BitVec 64) (n : Nat), env.regions[0]? = some (b,n) ∧
    b.toNat ≤ a.toNat ∧ a.toNat < b.toNat + cap

theorem covered {t : SState} {env : Env} {a : BitVec 64}
    (h : bounded cap t = true) (w : Written env t a) : stack cap env a := by
  obtain ⟨op,mem,b,n,region,lo,hi⟩ := w
  have ok := List.all_eq_true.mp h op mem
  simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  rw [ok.1] at region
  exact ⟨b,n,region,by omega,by omega⟩

def PrefixSound (cap : Nat) (blocks : List (List Directive × SState)) : Prop :=
  ∀ [Host] {env : Env} {ds : List Directive} {s : SState} {m : MachineData} {k i : Nat},
    (ds,s) ∈ blocks → i ≤ ds.length →
    (ds.take i).IsInfixAt Host.prog k →
    env.WF → Match env s m →
    (∀ t l, exec (ds.take i) s = some (t,.call l) →
      env.ret = (Host.addrOf (k + (ds.take i).length)).toBitVec) →
    ∃ t x, exec (ds.take i) s = some (t,x) ∧
      Eventually (step1 Host.exe) (fun st =>
        PcOk env x (Host.addrOf (k + (ds.take i).length)) st ∧
        SameOutside env.mem0 st.data.dmem (stack cap env)) ⟨m,Host.addrOf k⟩

theorem kraken (checked : blocks.all (audit cap) = true) : PrefixSound cap blocks := by
  intro host env ds s m k i mem hi place wf hm ret
  obtain ⟨t,x,hx,safe⟩ := every checked mem i hi
  refine ⟨t,x,hx,exec_then place hx wf ?_ hm ?_⟩
  · intro l eq
    subst x
    exact ret t l hx
  · intro st matched pc
    exact .done _ ⟨pc,fun a outside => matched.sameOutside wf a
      (fun w => outside (covered safe w))⟩

theorem preserve0 : PrefixSound 1056 group0 := kraken check0
#eval group0.map (fun p => p.1.length)
#print axioms check0
#print axioms preserve0
theorem preserve1 : PrefixSound 128 group1 := kraken check1
#eval group1.map (fun p => p.1.length)
#print axioms check1
#print axioms preserve1
theorem preserve2 : PrefixSound 224 group2 := kraken check2
#eval group2.map (fun p => p.1.length)
#print axioms check2
#print axioms preserve2
#print axioms every
#print axioms covered
#print axioms kraken
end NativeRustcX64.Sym.P533
