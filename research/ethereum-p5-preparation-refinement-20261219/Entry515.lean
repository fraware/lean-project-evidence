import Bridge514
namespace P515
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514

-- Ownership of each byte is single-valued. This harness uses separate
-- allocations even for the two inputs where shared aliasing is permitted.
inductive Role where
  | context | proof | program | scratch
  deriving DecidableEq

abbrev Ledger := Nat → Option Role
structure Loan (ledger : Ledger) (role : Role) (base : UInt64) (size : Nat) : Prop where
  limit : base.toNat + size < 2^64
  owns : ∀ i, i < size → ledger (base.toNat + i) = some role

theorem separate {l : Ledger} {r s : Role} {a b : UInt64} {n m : Nat}
    (x : Loan l r a n) (y : Loan l s b m) (different : r ≠ s)
    (hn : 0 < n) (hm : 0 < m) :
    a.toNat + n ≤ b.toNat ∨ b.toNat + m ≤ a.toNat := by
  by_cases h : a.toNat ≤ b.toNat
  · left
    by_contra bad
    have common := x.owns (b.toNat - a.toNat) (by omega)
    rw [Nat.add_sub_of_le h] at common
    exact different (Option.some.inj (common.symm.trans (y.owns 0 hm)))
  · right
    by_contra bad
    have common := y.owns (a.toNat - b.toNat) (by omega)
    rw [Nat.add_sub_of_le (by omega : b.toNat ≤ a.toNat)] at common
    exact different (Option.some.inj ((x.owns 0 hn).symm.trans common))

def octets (x : UInt64) : List UInt8 :=
  [(x.toNat / 1).toUInt8,
   (x.toNat / 256).toUInt8,
   (x.toNat / 65536).toUInt8,
   (x.toNat / 16777216).toUInt8,
   (x.toNat / 4294967296).toUInt8,
   (x.toNat / 1099511627776).toUInt8,
   (x.toNat / 281474976710656).toUInt8,
   (x.toNat / 72057594037927936).toUInt8]

theorem little (x : UInt64) : UInt64.ofNat (leNat (octets x)) = x := by
  have hn := x.toNat_lt
  have h : leNat (octets x) = x.toNat := by
    simp only [octets, leNat, List.foldr_cons, List.foldr_nil, Nat.toUInt8,
      UInt8.toNat_ofNat']
    omega
  rw [h]
  exact UInt64.ofNat_toNat

def Stored (m : Mem 64) (p : UInt64) (xs : List UInt64) : Prop :=
  ∀ i (hi : i < xs.length), m.loadBytes (wd p i).toBitVec 8 = some (octets xs[i])

theorem read {m : Mem 64} {p : UInt64} {xs : List UInt64} (h : Stored m p xs)
    (i : Nat) (hi : i < xs.length) : wordView m (wd p i) = some xs[i] := by
  simp [wordView, h i hi, little]

structure Call where
  ctx : UInt64
  proof : Pointer
  scratch : Pointer
  bytes : List UInt8
  pub : Vector UInt64 4
  count : UInt64

def areas (c : Call) (b : Buffer) : Areas :=
  ⟨c.proof.addr, b.base, c.scratch.addr, c.count⟩

def ten (c : Call) (b : Buffer) : List UInt64 :=
  [c.proof.addr,c.bytes.length.toUInt64,b.base,b.words.length.toUInt64,
   c.pub[0],c.pub[1],c.pub[2],c.pub[3],c.scratch.addr,c.count]

structure Allocations (l : Ledger) (c : Call) (b : Buffer) (m : Mem 64) : Prop where
  ctxRange : Loan l .context c.ctx 80
  bytesRange : Loan l .proof c.proof.addr c.bytes.length
  dataRange : Loan l .program b.base (8 * b.capacity)
  workRange : Loan l .scratch c.scratch.addr (8 * c.count.toNat)
  aligned : c.ctx.toNat % 8 = 0
  nonzero : c.ctx ≠ 0
  header : Stored m c.ctx (ten c b)
  input : ∀ i (hi : i < c.bytes.length),
    m.get? (c.proof.addr.toBitVec + BitVec.ofNat 64 i) = some c.bytes[i]
  cleared : Stored m c.scratch.addr (List.replicate c.count.toNat 0)

variable {l : Ledger} {c : Call} {b : Buffer} {m : Mem 64}

theorem header (h : Allocations l c b m) (len : b.words.length ≤ b.capacity) :
    ContextAt m c.ctx (areas c b) c.bytes b.words c.pub := by
  have hc := h.ctxRange.limit
  have hp := h.bytesRange.limit
  have hb := h.dataRange.limit
  refine {
    ctxSome := ?_
    proofPtr := read h.header 0 (by simp [ten])
    proofLen := read h.header 1 (by simp [ten])
    programPtr := read h.header 2 (by simp [ten])
    programLen := read h.header 3 (by simp [ten])
    pubWords := ?_
    workPtr := read h.header 8 (by simp [ten])
    workCount := read h.header 9 (by simp [ten])
    L64 := by omega
    n64 := by omega
    fitCtx := by change c.ctx.toNat + 80 ≤ 2^64; omega
    ctxAligned := h.aligned
    ctxNonzero := h.nonzero }
  · intro k hk
    have hi : k < (ten c b).length := hk
    rw [read h.header k hi]
    rfl
  · intro i hi
    have hc' : i = 0 ∨ i = 1 ∨ i = 2 ∨ i = 3 := by omega
    rcases hc' with rfl | rfl | rfl | rfl
    · exact read h.header 4 (by simp [ten])
    · exact read h.header 5 (by simp [ten])
    · exact read h.header 6 (by simp [ten])
    · exact read h.header 7 (by simp [ten])

theorem construct (h : Allocations l c b m) (len : b.words.length ≤ b.capacity)
    (program : ∀ i (hi : i < b.words.length), wordView m (wd b.base i) = some b.words[i]) :
    EntryPre m c.ctx (areas c b) c.bytes b.words c.pub := by
  have hd := h.dataRange.limit
  have hw := h.workRange.limit
  refine {
    toContextAt := header h len
    proofBytes := h.input
    programWords := program
    workSome := ?_
    fitProof := h.bytesRange.limit
    fitProgram := by change b.base.toNat + 8 * b.words.length ≤ 2^64; omega
    fitWork := Nat.le_of_lt hw
    disjCtxProof := fun hp => separate h.ctxRange h.bytesRange (by decide) (by decide) hp
    disjCtxProgram := ?_
    disjCtxWork := ?_
    disjProofWork := ?_
    disjProgramWork := ?_ }
  · intro k hk
    change k < c.count.toNat at hk
    have hv := read h.cleared k (by simpa using hk)
    change (wordView m (wd c.scratch.addr k)).isSome
    rw [hv]
    rfl
  · intro hn
    have sep := separate h.ctxRange h.dataRange (by decide) (by decide) (by omega)
    unfold Disj
    simp only [areas, ctxWords]
    omega
  · intro hn
    change 0 < c.count.toNat at hn
    exact separate h.ctxRange h.workRange (by decide) (by decide) (Nat.mul_pos (by decide : 0 < 8) hn)
  · intro hp hn
    change 0 < c.count.toNat at hn
    exact separate h.bytesRange h.workRange (by decide) hp (Nat.mul_pos (by decide : 0 < 8) hn)
  · intro hn hw'
    change 0 < c.count.toNat at hw'
    have sep := separate h.dataRange h.workRange (by decide) (by omega) (by omega)
    unfold Disj
    simp only [areas]
    omega

variable {M : Type} {g : Guest} {ops : Ops M} {past : List Event}
  {w entry z : World} {old : Versions} {prior : View}

theorem realizes (stored : Stored m b.base b.words)
    (bound : ∀ i, prior i ≤ old.last i) : Realizes w b m old prior := by
  intro i hi
  rw [read stored i hi, joined old w.next b prior i (bound i) hi]
  have h : (fill old b).versions.last i = old.last i + 1 := by simp [fill, hi]
  rw [← h, latest old b i hi]

theorem caller (size : g.code.length ≤ 2^34)
    (tr : History g ops (.free false) past (.complete b))
    (fresh : Fresh w b) (initial : Stored m b.base b.words)
    (bound : ∀ i, prior i ≤ old.last i)
    (pre : Steps (borrow w b m) entry) (body : Steps entry z)
    (alloc : Allocations l c b entry.mem) :
    EntryPre entry.mem c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧ Sealed b w.next (projectHeap z) := by
  have hv := (retention size tr rfl rfl (.nil _)).1
  have len := hv.1.2.2.2.1
  have hm : Realizes w b m old prior := realizes initial bound
  have h0 : Sealed b w.next (projectHeap (borrow w b m)) :=
    P513.acquire fresh (publication bound hm)
  have loan : (borrow w b m).loans w.next ≠ 0 := by simp [borrow]
  have live := protect len h0 (lift_steps loan pre).1
  have he := construct alloc len live.2.2
  let origins : Origins := ⟨c.proof,⟨w.next,b.base⟩,c.scratch⟩
  have checked : (readWire entry.mem c.ctx).bind
      (P514.bind origins c.bytes.length b.words.length c.pub c.count) = some origins := by
    rw [P514.context he]
    change P514.bind origins c.bytes.length b.words.length c.pub c.count (wire (areas c b) c.bytes b.words c.pub) = _
    exact retained.mpr ⟨rfl,rfl⟩
  have hb := bridge size tr fresh bound hm pre body c.ctx (areas c b) c.bytes b.words
    c.pub he c.proof c.scratch c.count origins checked
  exact ⟨he,hb.2.2.2.2⟩

#print axioms separate
#print axioms little
#print axioms read
#print axioms header
#print axioms construct
#print axioms realizes
#print axioms caller
end P515
