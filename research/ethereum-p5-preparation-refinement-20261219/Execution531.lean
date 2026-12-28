import Publication511
import Staged530
import Bridge.VmAsm.Statement.X64

namespace Execution531
open NativeRustc NativeRustcX64 VmAsm.Statement VmAsm.Statement.X64
open LeanVM.Parameters LeanVM.Semantics LeanVM.Protocol.KeccakHash LeanVM.Protocol.Verifier
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- The staging input supplies the allocation layout. Its old contents
-- are discarded. Preparation determines every word passed to the theorem.
def prepareJob {M : Type} (o : P511.Ops M) (code : List UInt64)
    (j : Staged530.Job) : Staged530.Job :=
  { j with b := { j.b with words := P511.prepare o code } }

def image (seed : Mem 64) (j : Staged530.Job) :=
  P517.install seed (Unified530.bytesAt (Staged530.project j))

theorem canonical {M : Type} (o : P511.Ops M) (code : List UInt64)
    (j : Staged530.Job) :
    (prepareJob o code j).b.words = NativeVm.Model.prepare code :=
  P511.all_blocks o code

-- Keep the machine obligations apart from the staged caller obligations.
structure Platform [Host] (j : Staged530.Job) (code : List UInt64)
    (s : MachineData) (ret : Int64) : Prop where
  placed : AllPlaced
  stack : StackOk s leanvmStackSizeX64
  retAt : BytesAt s.dmem (rspOf s)
    (LeanVM.Protocol.KeccakHash.wordBytes (UInt64.ofBitVec ret.toBitVec))
  tables : ∀ l ∈ NativeRustcVmX64.tableLabels,
    ReadOnlyBuf s.dmem (label l).toBitVec (tableBytes l) s
  apart : ∀ r ∈ callerRegions (ctxOf s) (P515.areas j.c j.b) j.c.bytes.length
      (NativeVm.Model.prepare code).length, 0 < r.2 →
    Apart r.1 r.2 (stackBottom s leanvmStackSizeX64) (leanvmStackSizeX64 + retAddrSize) ∧
      ∀ t ∈ tableRegions, Apart r.1 r.2 t.1 t.2
  got : GotAt s leanvmStackSizeX64
    (callerRegions (ctxOf s) (P515.areas j.c j.b) j.c.bytes.length
      (NativeVm.Model.prepare code).length ++ tableRegions) ["memcpy", "memset"]

open Classical in
def Returns (host : Host) (bytes : List UInt8) (bytecode : List UInt64) (pub : Vector UInt64 4)
    (a : NativeVm.Entry.Areas) (initState : MachineData) (retAddr : Int64) : Prop :=
    letI : Host := host
    Eventually (step1 Host.exe)
      (fun finalState ↦
        finalState.pc = retAddr ∧
        rspOf finalState.data = rspOf initState + 8#64 ∧
        reg finalState.data .rax =
          (if NativeVm.Entry.CountsOk a bytes.length (NativeVm.Model.prepare bytecode).length ∧
              NativeVm.Entry.AreasOk a bytes.length then
            (if Id.run (verifyWith (m := Id) keccakF1600 (bytecode.map K.ofLane) pub bytes) then 1 else 0)
          else 0) ∧
        SameOutside initState.dmem finalState.data.dmem (fun p ↦
          InRange a.work.toBitVec (8 * workWords) p ∨
            InRange (stackBottom initState leanvmStackSizeX64) leanvmStackSizeX64 p) ∧
        Saved initState finalState.data ∧
        finalState.data.zmms = initState.zmms ∧
        finalState.data.df = initState.df)
      ⟨initState, label NativeRustcVmX64.Vm.LeanvmVerify.entryLabel⟩

def Composed : Prop :=
  ∀ [vmHost : Host] {M : Type} (o : P511.Ops M) (code : List UInt64) (raw : Staged530.Job)
    (seed : Mem 64) (q : Machine530.State) (s : MachineData) (ret : Int64),
    let j := prepareJob o code raw
    code.length ≤ 2^34 →
    Staged530.accept j = some q →
    P516.Ranges j.c j.b →
    s.dmem = image seed j →
    ctxOf s = j.c.ctx →
    Platform j code s ret →
    Staged530.Guarantees seed j q ∧
    j.b.words = NativeVm.Model.prepare code ∧
    Returns vmHost j.c.bytes code j.c.pub (P515.areas j.c j.b) s ret

theorem compose (machine : VmAsm.Statement.X64.VerifyCorrect) : Composed := by
  intro host M o code raw seed q s ret j size ok ranges memory ctx plat
  have staged := Staged530.simulation seed j q ok ranges
  have eq : j.b.words = NativeVm.Model.prepare code := canonical o code raw
  have entry : NativeVm.Entry.EntryPre s.dmem (ctxOf s) (P515.areas j.c j.b)
      j.c.bytes (NativeVm.Model.prepare code) j.c.pub := by
    rw [memory,ctx,← eq]
    exact staged.2.2.2.2.2.2.2.2
  have fit : code.length < 2^64 := by omega
  exact ⟨staged,eq,@machine host plat.placed j.c.bytes code j.c.pub
    (P515.areas j.c j.b) s ret entry fit plat.stack plat.retAt plat.tables plat.apart plat.got⟩

#print axioms canonical
#print axioms compose
end Execution531
