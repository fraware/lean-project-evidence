import Unified530
import Plan530

namespace Staged530
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P515 P516 P517
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- Construct a single trace by phases. Only the transfer phase writes the
-- prepared range. Calling code writes the other three ranges after the read.
inductive Phase where
  | prepare (ops : List Plan530.Extra)
  | transfer (stamp writer : Nat) (h : Session530.Handle)
  | interleave (ops : List Plan530.Extra)
  | acquire (stamp reader sourceId : Nat)
  | call (ops : List Ledger529.Op)

def stores : Phase → List Unified530.Region
  | .transfer _ _ _ => [.program]
  | .call _ => [.input,.scratch,.header]
  | _ => []

structure Job where
  c : Call
  b : Buffer
  l : Ledger529.Ledger
  plan : Plan530.Plan
  older : Writes

def payload (j : Job) :=
  Session530.handle j.l j.b.base.toNat j.b.words.length j.b.capacity

def trace (j : Job) : List Phase :=
  [.prepare j.plan.setup, .transfer j.plan.releaseId j.plan.writer (payload j),
   .interleave j.plan.betweenCalls,
   .acquire j.plan.readId j.plan.reader j.plan.sourceId, .call j.plan.active]

def project (j : Job) : Unified530.Run :=
  ⟨j.c,j.b,j.l,Plan530.request j.plan (payload j),(trace j).flatMap stores,j.older⟩

def accept (j : Job) :=
  Session530.check j.l j.b.base.toNat j.b.words.length j.b.capacity
    (Plan530.request j.plan (payload j))

theorem erasure (j : Job) : Unified530.execute (project j) = accept j := by
  rfl

-- The ledger's zero-based reserved cell corresponds to the nonzero
-- generation index returned by lpe_generation_512.
def Guarantees (m : Mem 64) (j : Job) (s : Machine530.State) : Prop :=
  let x := project j
  let entry := install m (Unified530.bytesAt x)
  Machine530.run (Session530.history x.request) = some s ∧
  Plan530.Transfer j.plan s ∧
  Session530.Live j.l j.b.base.toNat x.request ∧
  (∀ old, old < j.l.next + 1 → P520.Protected old (j.l.next + 1) j.b entry) ∧
  P528.Snapshot entry j.c j.b ∧ P528.Invocation entry j.c j.b

theorem simulation (m : Mem 64) (j : Job) (s : Machine530.State)
    (ok : accept j = some s) (bounds : Ranges j.c j.b) : Guarantees m j s := by
  have runOK := (erasure j).trans ok
  obtain ⟨raw,_,_,live,snap,inv⟩ := Unified530.unified m (project j) s runOK bounds
  exact ⟨raw,Plan530.bound j.plan ok,live,fun _ lt => P520.protectedLoan lt _ _,snap,inv⟩

-- A small nonvacuity witness for the model. The program itself is arbitrary.
def exampleJob : Job :=
  ⟨⟨4096,⟨2,8192⟩,⟨3,16384⟩,[9,8,7],Vector.replicate 4 0,100196⟩,
   ⟨12000,12288,3,[4,5]⟩,Session530.initial,Plan530.trialPlan,[]⟩

theorem inhabited (m : Mem 64) : ∃ s, Guarantees m exampleJob s := by
  have ok : (accept exampleJob).isSome = true := by decide +kernel
  obtain ⟨s,h⟩ := Option.isSome_iff_exists.mp ok
  exact ⟨s,simulation m exampleJob s h (by decide +kernel)⟩

#print axioms erasure
#print axioms simulation
#print axioms inhabited
end Staged530
