import Tickets516
namespace P516
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515

-- Half-open ranges. Inclusive end-of-address-space is excluded to match Loan.
abbrev ApartN (p n q m : Nat) := p + n ≤ q ∨ q + m ≤ p
abbrev Good (ctx proof bytes program cap scratch count : Nat) :=
  ctx ≠ 0 ∧ ctx % 8 = 0 ∧ ctx + 80 < 2^64 ∧ proof + bytes < 2^64 ∧
  program + 8*cap < 2^64 ∧ scratch + 8*count < 2^64 ∧
  ApartN ctx 80 proof bytes ∧ ApartN ctx 80 program (8*cap) ∧
  ApartN ctx 80 scratch (8*count) ∧ ApartN proof bytes program (8*cap) ∧
  ApartN proof bytes scratch (8*count) ∧ ApartN program (8*cap) scratch (8*count)

def ledger (c : Call) (b : Buffer) : Ledger := fun p =>
  if c.ctx.toNat ≤ p ∧ p < c.ctx.toNat + 80 then some .context
  else if c.proof.addr.toNat ≤ p ∧ p < c.proof.addr.toNat + c.bytes.length then some .proof
  else if b.base.toNat ≤ p ∧ p < b.base.toNat + 8*b.capacity then some .program
  else if c.scratch.addr.toNat ≤ p ∧ p < c.scratch.addr.toNat + 8*c.count.toNat then some .scratch
  else none

abbrev Ranges (c : Call) (b : Buffer) :=
  Good c.ctx.toNat c.proof.addr.toNat c.bytes.length b.base.toNat
    b.capacity c.scratch.addr.toNat c.count.toNat

-- Actual loads may be supplied as raw groups of eight octets, with the
-- separate caller-side equation checked independently of the memory image.
def Raw (m : Mem 64) (base : UInt64) (chunks : List (List UInt8)) :=
  ∀ i (hi : i < chunks.length), m.loadBytes (wd base i).toBitVec 8 = some chunks[i]

variable {m : Mem 64} {c : Call} {b : Buffer} {chunks : List (List UInt8)}

theorem decoded_words {base : UInt64} {ws : List UInt64}
    (raw : Raw m base chunks) (eq : ws.map octets = chunks) : Stored m base ws := by
  subst chunks
  intro i hi
  have hr := raw i (by simpa using hi)
  rw [List.getElem_map] at hr
  exact hr

theorem allocate (bounds : Ranges c b)
    (raw : Raw m c.ctx chunks) (eq : (ten c b).map octets = chunks)
    (input : ∀ i (hi : i < c.bytes.length),
      m.get? (c.proof.addr.toBitVec + BitVec.ofNat 64 i) = some c.bytes[i])
    (zero : Stored m c.scratch.addr (List.replicate c.count.toNat 0)) :
    Allocations (ledger c b) c b m := by
  obtain ⟨nz,aligned,hc,hp,hb,hs,cp,cb,cs,pb,ps,bs⟩ := bounds
  unfold ApartN at cp cb cs pb ps bs
  refine ⟨⟨hc,?_⟩,⟨hp,?_⟩,⟨hb,?_⟩,⟨hs,?_⟩,aligned,?_,decoded_words raw eq,input,zero⟩
  · intro i hi
    unfold ledger
    rw [ite_eq_left (by omega)]
  · intro i hi
    unfold ledger
    rw [ite_eq_right (by omega), ite_eq_left (by omega)]
  · intro i hi
    unfold ledger
    rw [ite_eq_right (by omega), ite_eq_right (by omega), ite_eq_left (by omega)]
  · intro i hi
    unfold ledger
    rw [ite_eq_right (by omega), ite_eq_right (by omega), ite_eq_right (by omega),
      ite_eq_left (by omega)]
  · intro he
    exact nz (by rw [he]; rfl)

-- Only program generations are tracked in this initial world.
def startWorld (m : Mem 64) : World := ⟨m,fun _ => none,fun _ => 0,1⟩

theorem first_fresh (b : Buffer) (m : Mem 64) : Fresh (startWorld m) b :=
  ⟨by change (1 : Nat) ≠ 0; decide,fun _ => by simp [startWorld],fun _ _ => rfl⟩

theorem first_frozen (p : Pointer) (inside : region b p.addr) :
    ¬ writeOK (borrow (startWorld m) b m) p := shared (first_fresh b m) inside

variable {M : Type} {g : Guest} {ops : Ops M} {xs : List Rmw} {x : Nat}
  {tickets : List Nat} {w : Rmw} {z : World}

-- A first program generation at the entry boundary. A reader has seen zero.
-- No assumed EntryPre, publication replay, external ledger, clock bound or
-- pre-entry steps. This specialization uses a synchronous initial snapshot.
theorem entry516 (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (execution : Exec xs x tickets) (rf : w ∈ xs) (seen : w.new = 0)
    (readerId : Nat) (bounds : Ranges c b)
    (raw : Raw m c.ctx chunks) (eq : (ten c b).map octets = chunks)
    (input : ∀ i (hi : i < c.bytes.length),
      m.get? (c.proof.addr.toBitVec + BitVec.ofNat 64 i) = some c.bytes[i])
    (zero : Stored m c.scratch.addr (List.replicate c.count.toNat 0))
    (program : Stored m b.base b.words)
    (body : Steps (borrow (startWorld m) b m) z) :
    EntryPre m c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧ Sealed b 1 (projectHeap z) := by
  have replayed := (projection hl hw execution rf seen [readerId]).2.2
  exact fromOps hl hw (old := ⟨fun _ => 0,fun _ _ => 0⟩) (prior := fun _ => 0)
    replayed size (first_fresh b m) program (fun _ => Nat.le_refl _) (.stop _) body
    (allocate bounds raw eq input zero)

#print axioms decoded_words
#print axioms allocate
#print axioms first_fresh
#print axioms first_frozen
#print axioms entry516
end P516
