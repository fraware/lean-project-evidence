import Bridge.VmAsm.Statement.X64

/-!
P2: composing caller-supplied program identity with x86-64 machine correctness.

This is a conditional composition theorem parameterized by upstream VerifyCorrect,
not a proof about an arbitrary deployed ELF. Its intended-program premise is
observedWords = NativeVm.Model.prepare intendedBytecode, and its complete
memory/ABI/placement premises are exactly those in upstream VerifyCorrect.

The actual aggregation guest bytecode and observed cached bytes are established
in separate empirical CI gates. No theorem here assumes that a hash match
proves Rust preparation, arbitrary process memory, or OS-loaded ELF semantics.

The upstream verifyWith theorem itself does not test valid LeanISA program
shape. External admission remains an explicit obligation for full-system claims.
-/

namespace P2CallerComposition

open NativeRustc NativeRustcX64 VmAsm.Statement VmAsm.Statement.X64
open LeanVM.Parameters LeanVM.Semantics LeanVM.Protocol.Verifier

/--
A complete *conditional* x86-64 contract for the intended program.

The identity premise is on the words actually read at caller memory entry,
not a Rust callback argument, raw program length, or reconstructed IV.
All other premises are identical to the upstream verifier theorem.
Stack, return address, read-only tables, GOT, memory separation and host
placement are not inferred from a debugger trace.
-/
open Classical in
theorem transports_verifier_correctness
    [Host]
    (hMachine : VerifyCorrect)
    (hPlaced : AllPlaced)
    (proof : List UInt8)
    (intendedBytecode observedWords : List UInt64)
    (pub : Vector UInt64 4)
    (areas : NativeVm.Entry.Areas)
    (initial : MachineData)
    (retAddr : Int64)
    (hIdentity : observedWords = NativeVm.Model.prepare intendedBytecode)
    (hEntry : NativeVm.Entry.EntryPre initial.dmem (ctxOf initial) areas
      proof observedWords pub)
    (hBytecodeLen : intendedBytecode.length < 2 ^ 64)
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
          (if NativeVm.Entry.CountsOk areas proof.length
                (NativeVm.Model.prepare intendedBytecode).length ∧
              NativeVm.Entry.AreasOk areas proof.length then
            (if Id.run (verifyWith (m := Id) keccakF1600
                (intendedBytecode.map K.ofLane) pub proof) then 1 else 0)
          else 0) ∧
        SameOutside initial.dmem finalState.data.dmem (fun p ↦
          InRange areas.work.toBitVec (8 * workWords) p ∨
            InRange (stackBottom initial leanvmStackSizeX64) leanvmStackSizeX64 p) ∧
        Saved initial finalState.data ∧
        finalState.data.zmms = initial.zmms ∧
        finalState.data.df = initial.df)
      ⟨initial, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩ := by
  -- Substitution transports the actual entry-memory predicate and all
  -- region/GOT disjointness predicates; no trust inference is introduced.
  subst observedWords
  exact hMachine hPlaced proof intendedBytecode
    pub areas initial retAddr hEntry hBytecodeLen hStack hRet hTables hCallerApart hGot

end P2CallerComposition

#print axioms P2CallerComposition.transports_verifier_correctness
