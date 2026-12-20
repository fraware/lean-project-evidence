import Bridge.VmAsm.Statement.X64
import P5Size
import P4CallerBinding

/- Conditional on the upstream machine contract and the actual memory witnesses. -/
namespace P5Execution

open NativeRustcVm (wordView)
open NativeVm.Transcript (wd)
open NativeRustc NativeRustcX64 VmAsm.Statement VmAsm.Statement.X64
open LeanVM.Parameters LeanVM.Semantics LeanVM.Protocol.Verifier
open Classical


theorem intended_execution
    [Host]
    (hMachine : VerifyCorrect)
    (hPlaced : AllPlaced)
    (proof : List UInt8)
    (intendedBytecode observedWords : List UInt64)
    (pub : Vector UInt64 4)
    (areas : NativeVm.Entry.Areas)
    (initial : MachineData)
    (retAddr : Int64)
    (hLength : (NativeVm.Model.prepare intendedBytecode).length = observedWords.length)
    (hCanonical : ∀ i (hi : i < (NativeVm.Model.prepare intendedBytecode).length),
      wordView initial.dmem (wd areas.program i) = some (NativeVm.Model.prepare intendedBytecode)[i])
    (hEntry : NativeVm.Entry.EntryPre initial.dmem (ctxOf initial) areas
      proof observedWords pub)
    (hSize : intendedBytecode.length ≤ 2 ^ 30)
    (hProof : proof.length < 2 ^ 32)
    (hWork : workWords ≤ areas.workCount.toNat)
    (hAreas : NativeVm.Entry.AreasOk areas proof.length)
    (hStack : StackOk initial leanvmStackSizeX64)
    (hRet : BytesAt initial.dmem (rspOf initial)
      (LeanVM.Protocol.KeccakHash.wordBytes (UInt64.ofBitVec retAddr.toBitVec)))
    (hTables : ∀ l ∈ NativeRustcVmX64.tableLabels,
      ReadOnlyBuf initial.dmem (label l).toBitVec (tableBytes l) initial)
    (hCallerApart : ∀ r ∈ callerRegions (ctxOf initial) areas proof.length
        observedWords.length, 0 < r.2 →
      Apart r.1 r.2 (stackBottom initial leanvmStackSizeX64)
          (leanvmStackSizeX64 + retAddrSize) ∧
        ∀ t ∈ tableRegions, Apart r.1 r.2 t.1 t.2)
    (hGot : GotAt initial leanvmStackSizeX64
      (callerRegions (ctxOf initial) areas proof.length observedWords.length ++
        tableRegions) ["memcpy", "memset"]) :
    Eventually (step1 Host.exe)
      (fun finalState ↦
        finalState.pc = retAddr ∧
        rspOf finalState.data = rspOf initial + 8#64 ∧
        reg finalState.data .rax =
          (if Id.run (verifyWith (m := Id) keccakF1600
                (intendedBytecode.map K.ofLane) pub proof) then 1 else 0) ∧
        SameOutside initial.dmem finalState.data.dmem (fun p ↦
          InRange areas.work.toBitVec (8 * workWords) p ∨
            InRange (stackBottom initial leanvmStackSizeX64) leanvmStackSizeX64 p) ∧
        Saved initial finalState.data ∧
        finalState.data.zmms = initial.zmms ∧
        finalState.data.df = initial.df)
      ⟨initial, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  have hIdentity := P4CallerBinding.entry_program_is_canonical initial.dmem
    (ctxOf initial) areas proof observedWords intendedBytecode pub hEntry hLength hCanonical
  subst observedWords
  have hc : NativeVm.Entry.CountsOk areas proof.length
      (NativeVm.Model.prepare intendedBytecode).length :=
    ⟨hProof, P5.prepared_fits intendedBytecode hSize, hWork⟩
  have hx := hMachine hPlaced proof intendedBytecode pub areas initial retAddr hEntry
    (by omega) hStack hRet hTables hCallerApart hGot
  simpa only [ite_eq_left (And.intro hc hAreas)] using hx

end P5Execution
#print axioms P5Execution.intended_execution
