import Nested533
import Loop533
import NativeRustcVmX64.Field.EWMul
import NativeRustcVmX64.Field.Clmul
namespace NativeRustcX64.Sym.P533
open NativeRustcVmX64.Field
set_option linter.concreteInstances false
set_option maxHeartbeats 64000000
set_option maxRecDepth 65536

open NativeRustcVmX64.Vm.Clmul NativeRustcVmX64.Field.Clmul in
def product538 : List (List Directive × SState) :=
  [(slice b0 0 98, frameS 56),
   (slice b0 98 17, reverseLeft.out.setReg .r12 (some (.var 0))),
   (slice b0 115 67, reverseRight.out.setReg .rcx (some (.var 1))),
   (slice b0 182 30, multiply.out.setReg .rsi (some (.var 2)))]

open NativeRustcVmX64.Vm.EWMul NativeRustcVmX64.Field.EWMul in
def calls538 : List (List Directive × SState) :=
  [(b0,entryS),(b1,limbsS),(b2,limbsS),(b3,midS 128),(b4,midS 128),(b5,midS 128)]

open NativeRustcVmX64.Vm.EWMul NativeRustcVmX64.Field.EWMul in
def stores538 : List (List Directive × SState) := [(b6,reduceS0)]

theorem leaf538 : PrefixSound 56 product538 := kraken (by decide +kernel)
theorem callsFit538 : calls538.all (audit 128) = true := by decide +kernel
theorem storesFit538 : Cuts533.PrefixSound stores538 := Cuts533.kraken (by decide +kernel)

-- The first three blocks allow overlapping read-only operands.
theorem callsSafe538 [Host] {env : Env} {ds : List Directive} {s : SState}
    {m : MachineData} {k i : Nat} (mem : (ds,s) ∈ calls538) (hi : i ≤ ds.length)
    (place : (ds.take i).IsInfixAt Host.prog k) (wf : env.WFRo) (hm : Match env s m)
    (ret : ∀ t l, exec (ds.take i) s = some (t,.call l) →
      env.ret = (Host.addrOf (k + (ds.take i).length)).toBitVec) :
    ∃ t x, exec (ds.take i) s = some (t,x) ∧
      Eventually (step1 Host.exe) (fun st =>
        PcOk env x (Host.addrOf (k + (ds.take i).length)) st ∧
        SameOutside env.mem0 st.data.dmem (stack 128 env)) ⟨m,Host.addrOf k⟩ := by
  obtain ⟨t,x,hx,safe⟩ := every callsFit538 mem i hi
  refine ⟨t,x,hx,exec_then_ro place hx wf ?_ hm ?_⟩
  · intro l eq
    subst x
    exact ret t l hx
  · intro st matched pc
    refine .done _ ⟨pc,?_⟩
    intro a outside
    rw [matched.get?_mem0_ro wf (fun w => outside (covered safe w))]

theorem callsPlain538 : PrefixSound 128 calls538 := kraken callsFit538
#eval (calls538 ++ stores538 ++ product538).map (fun p => p.1.length)
#print axioms callsSafe538
#print axioms callsPlain538
#print axioms leaf538
#print axioms storesFit538
end NativeRustcX64.Sym.P533
