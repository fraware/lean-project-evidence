import Bind538

namespace NativeRustcVmX64.Arrays.EqKernel
open NativeRustcX64 NativeRustcX64.Sym NativeRustcVmX64.Vm.EqKernel NativeRustcVmX64.Field
open VmAsm.Statement.X64
set_option linter.concreteInstances false
set_option maxHeartbeats 8000000
set_option maxRecDepth 16384
variable [Host] {k : Nat} {m : MachineData} {u : MachineState}

-- Both symbolic environments come from the particular pair reached.
-- At the multiply return the rest of the computation still reaches q.
def checkpoint538 (k : Nat) (m : MachineData) (i j : Nat) (q : MachineState → Prop)
    (s : MachineState) : Prop :=
  s.pc = Host.addrOf (k+b9Offset) ∧ IInv m i j s.data ∧
  Eventually (step1 Host.exe) (fun v =>
    v.pc = Host.addrOf (k+b10Offset) ∧ B m v.data ∧
    local537 b9 (midS 112) (k+b9Offset) s.data ∧
    local537 b10 storeS (k+b10Offset) v.data ∧ Eventually (step1 Host.exe) q v) s

theorem pairAt538 {i j n target : Nat} {p q : MachineState → Prop}
    (path : pairs537 k m i p n j u)
    (cont : ∀ s, p s → Eventually (step1 Host.exe) q s)
    (lo : j ≤ target) (hi : target < j+n) :
    Eventually (step1 Host.exe) (checkpoint538 k m i target q) u := by
  induction n generalizing u j with
  | zero => omega
  | succ n ih =>
    rw [pairs537] at path
    obtain ⟨pc,inv,reached⟩ := path
    by_cases atTarget : j = target
    · subst target
      refine .done _ ⟨pc,inv,Eventually.mono reached ?_⟩
      rintro v ⟨ret,b,c9,c10,tail⟩
      exact ⟨ret,b,c9,c10,Eventually.bind tail fun _ h => Eventually.bind (pairsEnd538 h) cont⟩
    · refine Eventually.bind reached fun _ h => Eventually.bind h.2.2.2.2 ?_
      exact fun _ tail => ih tail (by omega) (by omega)

theorem roundAt538 {i n row col : Nat} {q : MachineState → Prop}
    (path : threaded538 k m q n i u)
    (lo : i ≤ row) (hi : row < i+n) (bound : col < 2^row) :
    Eventually (step1 Host.exe) (checkpoint538 k m row col q) u := by
  induction n generalizing u i with
  | zero => omega
  | succ n ih =>
    rw [threaded538] at path
    refine Eventually.bind path.2.2 fun _ pairs => ?_
    by_cases atRow : i = row
    · subst row
      refine pairAt538 pairs ?_ (Nat.zero_le _) (by simpa using bound)
      exact fun _ next => Eventually.bind next fun _ t => return538 t
    · refine Eventually.bind (pairsEnd538 pairs) fun _ next => Eventually.bind next ?_
      exact fun _ later => ih later (by omega) (by omega)

-- The caller needs only the public EqKernel entry condition, capacity and
-- valid indices. No loop-header invariant is required as an input.
theorem indexed538 (hp : AllPlaced) :
    ∃ k, Placed code k ∧ ∀ (m : MachineData) (row col : Nat) (q : MachineState → Prop),
      EqKernelPre m → 2^np m ≤ len m → row < np m → col < 2^row →
      (∀ s, Post m s → Eventually (step1 Host.exe) q s) →
      Eventually (step1 Host.exe) (checkpoint538 k m row col q)
        ⟨m,Labels.label NativeRustcVmX64.Vm.EqKernel.entryLabel⟩ := by
  obtain ⟨p,placed,run⟩ := loop537 hp
  refine ⟨p,placed,?_⟩
  intro d row col q pre capacity hi bound cont
  have reached := run d pre
  rw [ite_eq_left capacity, ite_eq_right (show np d ≠ 0 by omega)] at reached
  exact Eventually.bind reached fun _ h =>
    roundAt538 (thread538 h cont) (Nat.zero_le row) (by omega) bound

#print axioms pairAt538
#print axioms roundAt538
#print axioms indexed538
end NativeRustcVmX64.Arrays.EqKernel
