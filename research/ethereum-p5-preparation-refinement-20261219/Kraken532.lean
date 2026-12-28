import NativeRustcVmX64.Top.Leanvm.Exec
import Elf.X64.Sym.Run

namespace NativeRustcX64.Sym.P532
open NativeRustcVmX64.Vm.LeanvmVerify NativeRustcVmX64.Top.Leanvm
set_option maxHeartbeats 16000000
set_option maxRecDepth 16384

-- Test every prefix independently, including labels and the final control transfer.
def blocks : List (List Directive × SState) :=
  [(b0, entryS),
   (b1, entryS),
   (b2, entryS),
   (b3, entryS),
   (b4, entryS),
   (b5, ctxS),
   (b6, bodyS),
   (b7, retS),
   (b8, retS),
   (b9, bodyS),
   (b10, bodyS),
   (b11, bodyS),
   (b12, bodyS),
   (b13, bodyS)]

def bounded (s : SState) : Bool :=
  s.mem.all fun w => w.r == 0 && decide (w.off + w.n ≤ 48)

def audit (p : List Directive × SState) : Bool :=
  (List.range (p.1.length + 1)).all fun i =>
    match exec (p.1.take i) p.2 with
    | none => false
    | some (s,_) => bounded s

theorem checked : blocks.all audit = true := by decide +kernel

theorem every {ds : List Directive} {s : SState} (mem : (ds,s) ∈ blocks)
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
  ∃ (b : BitVec 64) (n : Nat), env.regions[0]? = some (b,n) ∧
    b.toNat ≤ a.toNat ∧ a.toNat < b.toNat + 48

theorem covered {t : SState} {env : Env} {a : BitVec 64}
    (h : bounded t = true) (w : Written env t a) : stack env a := by
  obtain ⟨op,mem,b,n,region,lo,hi⟩ := w
  have ok := List.all_eq_true.mp h op mem
  simp only [Bool.and_eq_true,beq_iff_eq,decide_eq_true_eq] at ok
  rw [ok.1] at region
  exact ⟨b,n,region,by omega,by omega⟩

def PrefixSound : Prop :=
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

theorem kraken : PrefixSound := by
  intro host env ds s m k i mem hi place wf hm ret
  obtain ⟨t,x,hx,safe⟩ := every mem i hi
  refine ⟨t,x,hx,exec_then place hx wf ?_ hm ?_⟩
  · intro l eq
    subst x
    exact ret t l hx
  · intro st matched pc
    exact .done _ ⟨pc,fun a outside => matched.sameOutside wf a
      (fun w => outside (covered safe w))⟩

#eval blocks.map (fun p => p.1.length)
#print axioms checked
#print axioms every
#print axioms covered
#print axioms kraken
end NativeRustcX64.Sym.P532
