import Entry527
namespace P528
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518 P527
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- The memory under test is arbitrary. No overlay or writes to m are allowed.
-- The observations are grouped reads at the actual ABI offsets.
structure Snapshot (m : Mem 64) (c : Call) (b : Buffer) : Prop where
  bounds : Ranges c b
  ctxBytes : Raw m c.ctx ((ten c b).map octets)
  proofBytes : ∀ i (hi : i < c.bytes.length),
    m.get? (c.proof.addr.toBitVec + BitVec.ofNat 64 i) = some c.bytes[i]
  dataBytes : Raw m b.base (b.words.map octets)
  zeroBytes : Raw m c.scratch.addr ((List.replicate c.count.toNat (0 : UInt64)).map octets)

def Invocation (m : Mem 64) (c : Call) (b : Buffer) : Prop :=
  wordView m (wd c.ctx 2) = some b.base ∧
  wordView m (wd c.ctx 3) = some b.words.length.toUInt64 ∧
  Stored m b.base b.words ∧
  EntryPre m c.ctx (areas c b) c.bytes b.words c.pub

theorem physical {m : Mem 64} {c : Call} {b : Buffer}
    (h : Snapshot m c b) (len : b.words.length ≤ b.capacity) :
    Invocation m c b := by
  have allocated := P516.allocate h.bounds h.ctxBytes rfl h.proofBytes
    (P516.decoded_words h.zeroBytes rfl)
  have data : Stored m b.base b.words := P516.decoded_words h.dataBytes rfl
  exact ⟨P515.read allocated.header 2 (by simp [ten]),
    P515.read allocated.header 3 (by simp [ten]),data,
    P515.construct allocated len (P515.read data)⟩

-- Arbitrary observed base and allocation ticket, independent of logical time.
-- Quantify over all covered calls, including a different scratch per call.
theorem repeated {u : P520.Row} {rs : List P520.Row} {d : Bool}
    (valid : P527.check d u rs = true) (b : Buffer) (gen : Nat)
    (live : 0 < gen) (len : b.words.length ≤ b.capacity) :
    let produce := fun f => P527.Descriptor.mk f gen b
    ∃ k w a x, P527.Link u rs k w a ∧ x = produce ⟨k,w.tid⟩ ∧
      P527.replay d (u :: rs) produce = some (P526.heldSlot (P527.key x) x,x) ∧
      ∀ (m : Mem 64) (c : Call), Snapshot m c b →
        Invocation m c x.buffer ∧
        Sealed x.buffer gen (projectHeap (P527.loan x m)) := by
  let produce := fun f => P527.Descriptor.mk f gen b
  obtain ⟨k,w,a,link⟩ := P527.derive valid
  refine ⟨k,w,a,produce ⟨k,w.tid⟩,link,rfl,P527.atWinner link d produce,?_⟩
  intro m c snap
  have h := physical snap len
  exact ⟨h,P527.borrowed (x := produce ⟨k,w.tid⟩) (m := m) live
    (P515.read h.2.2.1)⟩

#print axioms physical
#print axioms repeated
end P528
