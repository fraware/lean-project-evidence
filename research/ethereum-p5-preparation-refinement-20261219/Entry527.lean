import Publication527
import Places526

namespace P527
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- A bump allocation in a fresh suffix. The first 32 bytes are reserved
-- for the object. No native Vec field layout is inferred from this pad.
def high (c : Call) (g : Guest) : Nat :=
  max (max (c.ctx.toNat + 80) (c.proof.addr.toNat + c.bytes.length))
      (max (c.scratch.addr.toNat + 8*c.count.toNat) (g.base.toNat + 8*g.code.length))

def objectBase (c : Call) (g : Guest) := 8 * (high c g / 8 + 1)

def allocateVec (c : Call) (g : Guest) (ws : List UInt64) : Buffer :=
  ⟨UInt64.ofNat (objectBase c g), UInt64.ofNat (objectBase c g + 32), ws.length, ws⟩

-- The old caller ranges are disjoint. No program address, capacity or
-- memory image is provided. Empty program extent is a neutral fourth range.
def Space (c : Call) (g : Guest) (n : Nat) : Prop :=
  Good c.ctx.toNat c.proof.addr.toNat c.bytes.length 0 0
    c.scratch.addr.toNat c.count.toNat ∧ objectBase c g + 32 + 8*n < 2^64

theorem allocation {c : Call} {g : Guest} {ws : List UInt64}
    (room : Space c g ws.length) :
    Layout g (allocateVec c g ws) ∧ Ranges c (allocateVec c g ws) ∧
    high c g < (allocateVec c g ws).objectAddr.toNat ∧
    (allocateVec c g ws).objectAddr.toNat + 32 = (allocateVec c g ws).base.toNat := by
  obtain ⟨good,fit⟩ := room
  have above : high c g < objectBase c g := by unfold objectBase; omega
  have align : objectBase c g % 8 = 0 := by unfold objectBase; omega
  have obj : (UInt64.ofNat (objectBase c g)).toNat = objectBase c g := by
    rw [UInt64.toNat_ofNat']; omega
  have data : (UInt64.ofNat (objectBase c g + 32)).toNat = objectBase c g + 32 := by
    rw [UInt64.toNat_ofNat']; omega
  have co : UInt64.ofNat (objectBase c g) ≠ 0 := by
    intro eq
    rw [eq] at obj
    change 0 = _ at obj
    omega
  have cd : UInt64.ofNat (objectBase c g + 32) ≠ 0 := by
    intro eq
    rw [eq] at data
    change 0 = _ at data
    omega
  have limits : c.ctx.toNat + 80 ≤ high c g ∧
      c.proof.addr.toNat + c.bytes.length ≤ high c g ∧
      c.scratch.addr.toNat + 8*c.count.toNat ≤ high c g ∧
      g.base.toNat + 8*g.code.length ≤ high c g := by
    unfold high
    omega
  refine ⟨⟨co,cd,?_,Nat.le_refl _,?_,Or.inl ?_⟩,?_,?_,?_⟩
  · simp only [allocateVec,data]; omega
  · simp only [allocateVec,data]; omega
  · simp only [allocateVec,data]; omega
  · unfold Ranges
    simp only [allocateVec,data]
    unfold Good ApartN at good ⊢
    omega
  · simp only [allocateVec,obj]; exact above
  · simp only [allocateVec,obj,data]

-- Generation is the chronological allocation ticket in this model.
-- Extra allocations before the trace are represented by the seed.
structure Descriptor where
  origin : Fill
  generation : Nat
  buffer : Buffer

def issue (seed : Nat) (f : Fill) (b : Buffer) : Descriptor :=
  ⟨f,seed + f.tick + 1,b⟩

def key (x : Descriptor) : P526.Key := ⟨x.buffer.objectAddr.toNat,x.generation⟩

def replay (d : Bool) (rs : List P520.Row) (produce : Fill → Descriptor) :=
  match marks rs with
  | [f] =>
    let x := produce f
    P526.fromSlice d .ok (key x) x
  | _ => none

def matchesLoan (x y : Descriptor) : Bool :=
  x.origin == y.origin && x.generation == y.generation &&
  x.buffer.objectAddr == y.buffer.objectAddr && x.buffer.base == y.buffer.base &&
  x.buffer.capacity == y.buffer.capacity && x.buffer.words == y.buffer.words

theorem exactDescriptor (x y : Descriptor) :
    matchesLoan x y = true ↔ x = y := by
  rcases x with ⟨f,i,⟨a,b,c,ws⟩⟩
  rcases y with ⟨f',i',⟨a',b',c',ws'⟩⟩
  simp [matchesLoan,and_assoc]

theorem rejectCopy {x y : Descriptor}
    (different : x.generation ≠ y.generation ∨ x.buffer.base ≠ y.buffer.base ∨
      x.buffer.objectAddr ≠ y.buffer.objectAddr ∨ x.origin ≠ y.origin) :
    matchesLoan x y = false := by
  cases h : matchesLoan x y with
  | false => rfl
  | true =>
    have eq := (exactDescriptor x y).mp h
    subst y
    simp at different

theorem atWinner {u : P520.Row} {rs : List P520.Row} {k : Nat} {w a : P521.Event}
    (h : Link u rs k w a) (d : Bool) (produce : Fill → Descriptor) :
    let x := produce ⟨k,w.tid⟩
    replay d (u :: rs) produce = some (P526.heldSlot (key x) x,x) := by
  unfold replay
  rw [h.one]
  exact P526.delivered _ _ _

-- Store program words and context using the byte-store semantics. Recover
-- both ABI words by reading the resulting image, not from a memory premise.
theorem descriptorWords {c : Call} {b : Buffer}
    (bounds : Ranges c b) (len : b.words.length ≤ b.capacity) (m : Mem 64) :
    wordView (install m (P517.init c b)) (wd c.ctx 2) = some b.base ∧
    wordView (install m (P517.init c b)) (wd c.ctx 3) = some b.words.length.toUInt64 ∧
    Stored (install m (P517.init c b)) b.base b.words := by
  have uniq := P518.distinct bounds len
  have headerAt : Stored (install m (P517.init c b)) c.ctx (ten c b) := by
    apply P517.stored uniq
    intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inl (.inl hp))
  refine ⟨P515.read headerAt 2 (by simp [ten]),P515.read headerAt 3 (by simp [ten]),?_⟩
  apply P517.stored uniq
  intro p hp
  simp only [P517.init,List.mem_append]
  exact .inl (.inr hp)

noncomputable def loan (x : Descriptor) (m : Mem 64) :=
  borrow (P520.initial x.generation m) x.buffer m

theorem borrowed {x : Descriptor} {m : Mem 64} (pos : 0 < x.generation)
    (bytesAt : ∀ i (hi : i < x.buffer.words.length),
      wordView m (wd x.buffer.base i) = some x.buffer.words[i]) :
    Sealed x.buffer x.generation (projectHeap (loan x m)) := by
  refine ⟨Nat.ne_of_gt pos,?_,bytesAt⟩
  intro i hi
  have own : (loan x m).owner (wd x.buffer.base i) = some x.generation :=
    (P520.protectedLoan pos x.buffer m ⟨x.generation,wd x.buffer.base i⟩ ⟨i,hi,rfl⟩).1
  have count : (loan x m).loans x.generation = 1 := by simp [loan,borrow,P520.initial]
  exact ⟨own,by simp [projectHeap,own,count]⟩

variable {u : P520.Row} {rs : List P520.Row} {d : Bool}
    {M : Type} {g : Guest} {c : Call} {xs : Writes}

-- The event and payload witnesses are outputs. Inputs are a raw history,
-- program, collection implementation, caller geometry and scratch effects.
theorem entry (m : Mem 64) (ops : P511.Ops M) (seed : Nat)
    (ok : check d u rs = true) (order : P522.ordered (u :: rs) = true)
    (size : g.code.length ≤ 2^34) (room : Space c g (P511.prepare ops g.code).length)
    (safe : Scratch c xs) :
    let produce := fun f => issue seed f (allocateVec c g (P511.prepare ops g.code))
    ∃ k w a x, Link u rs k w a ∧ x = produce ⟨k,w.tid⟩ ∧
      replay d (u :: rs) produce = some (P526.heldSlot (key x) x,x) ∧
      (∀ y, matchesLoan x y = true ↔ x = y) ∧
      let b := x.buffer
      let mem := install m (P517.init c b)
      wordView mem (wd c.ctx 2) = some b.base ∧
      wordView mem (wd c.ctx 3) = some b.words.length.toUInt64 ∧
      Stored mem b.base b.words ∧
      EntryPre mem c.ctx (areas c b) c.bytes b.words c.pub ∧
      b.words = NativeVm.Model.prepare g.code ∧
      Sealed b x.generation (projectHeap (loan x mem)) ∧
      Sealed b x.generation (projectHeap (loan x (install mem xs))) := by
  let b := allocateVec c g (P511.prepare ops g.code)
  let produce := fun f => issue seed f b
  obtain ⟨k,w,a,link⟩ := P527.derive ok
  let x := produce ⟨k,w.tid⟩
  have pos : 0 < x.generation := Nat.zero_lt_succ _
  have geo := allocation (ws := P511.prepare ops g.code) room
  have hl : Layout g b := geo.1
  have bounds : Ranges c b := geo.2.1
  have len := hl.2.2.2.1
  obtain ⟨z,hz,eq,_⟩ := P522.writerInMO link.writer link.observed.1
  obtain ⟨pre,ctrl⟩ := P522.orderSound order
  obtain ⟨q,run,read⟩ := completed_read (projectMO pre ctrl).1
    ⟨z,hz,eq.trans link.complete⟩ u.tid
  have res := caller517 (m := m) (ops := ops) hl rfl size run u.tid read bounds
    (P518.distinct bounds len) (scratchSteps bounds safe)
  have desc := descriptorWords bounds len m
  refine ⟨k,w,a,x,link,rfl,atWinner link d produce,exactDescriptor x,
    desc.1,desc.2.1,desc.2.2,res.1,res.2.1,borrowed pos ?_,borrowed pos ?_⟩
  · intro i hi
    exact P515.read desc.2.2 i hi
  · exact res.2.2.2.2

#print axioms allocation
#print axioms exactDescriptor
#print axioms rejectCopy
#print axioms atWinner
#print axioms descriptorWords
#print axioms borrowed
#print axioms entry
end P527
