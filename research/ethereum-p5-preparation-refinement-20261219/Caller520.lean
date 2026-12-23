import Retry520
namespace P520
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518

-- A failed attempt can never have exposed an earlier completion.
theorem failedClosed {rs : List Row} (h : accepts rs = true)
    (poison : current (mo rs) = 2) :
    (mo rs).reverse.filter (fun a => a.new == 0) = [] := by
  obtain ⟨p,run,_⟩ := derive (P520.projection h).1
  obtain ⟨ts,ex,_⟩ := simulate run
  obtain ⟨o,chain,_⟩ := exclusion ex
  rcases unique_source chain with ⟨bad,_⟩ | ⟨_,empty⟩
  · omega
  · exact empty

-- A separate linear slot monitor. An aborted initializer must leave
-- the slot empty. A queued bit can be set between fill and release.
inductive Phase where
  | empty | staged (owner : Nat) | sealedBy (owner writeId : Nat)
  deriving DecidableEq

def phase : List Row → Phase
  | [] => .empty
  | r :: rs =>
    if r.op = 4 then .staged r.tid
    else if r.op = 3 ∧ r.dst = 0 then .sealedBy r.tid r.id
    else phase rs

def fills : List Row → List Nat
  | [] => []
  | r :: rs => if r.op = 4 then r.tid :: fills rs else fills rs

def safeSlot (r : Row) (s : Phase) : Bool :=
  if r.op = 4 then decide (s = .empty)
  else if r.op = 3 ∧ r.dst = 0 then decide (s = .staged r.tid)
  else if r.op = 7 ∨ (r.op = 3 ∧ r.dst = 2) then decide (s = .empty)
  else if r.op = 5 then match s with
    | .sealedBy _ k => k == r.src
    | _ => false
  else true

def linear : List Row → Bool
  | [] => true
  | r :: rs => linear rs && safeSlot r (phase rs)

def occupants : Phase → List Nat
  | .empty => []
  | .staged u | .sealedBy u _ => [u]

theorem conservation {rs : List Row} (h : linear rs = true) :
    fills rs = occupants (phase rs) := by
  induction rs with
  | nil => rfl
  | cons r rs ih =>
    rw [linear,Bool.and_eq_true_iff] at h
    have old := ih h.1
    have ok := h.2
    rw [fills,phase]
    by_cases wrote : r.op = 4
    · simp [safeSlot,wrote] at ok
      rw [ite_eq_left wrote,ite_eq_left wrote,old,ok]
      rfl
    · rw [ite_eq_right wrote,ite_eq_right wrote,old]
      by_cases pub : r.op = 3 ∧ r.dst = 0
      · simp [safeSlot,wrote,pub] at ok
        rw [ite_eq_left pub,ok]
        rfl
      · rw [ite_eq_right pub]

theorem noFillOnFailure {r : Row} {rs : List Row}
    (h : linear (r :: rs) = true) (cause : r.op = 7 ∨ r.op = 3) (out : r.dst = 2) :
    fills (r :: rs) = [] := by
  have inv := conservation h
  have ok := (Bool.and_eq_true_iff.mp h).2
  rcases cause with e | e <;> simp [safeSlot,e,out] at ok <;>
    simpa [phase,e,out,ok,occupants] using inv

theorem singleOwner {u : Row} {rs : List Row} (h : linear (u :: rs) = true)
    (useOp : u.op = 5) :
    ∃ t, phase rs = .sealedBy t u.src ∧ fills (u :: rs) = [t] := by
  have inv := conservation h
  have ok := (Bool.and_eq_true_iff.mp h).2
  cases e : phase rs with
  | empty => simp [safeSlot,useOp,e] at ok
  | staged t => simp [safeSlot,useOp,e] at ok
  | sealedBy t k =>
    simp [safeSlot,useOp,e] at ok
    exact ⟨t,by rw [ok],by simpa [phase,useOp,e,occupants] using inv⟩

theorem image {c : Call} {b : Buffer} (m : Mem 64) (bounds : Ranges c b)
    (len : b.words.length ≤ b.capacity) :
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub := by
  have unique := distinct bounds len
  have sh : Stored (install m (P517.init c b)) c.ctx (ten c b) := by
    apply stored unique
    intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inl (.inl hp))
  have raw : Raw (install m (P517.init c b)) c.ctx ((ten c b).map octets) := by
    intro i hi
    rw [List.getElem_map]
    exact sh i (by simpa using hi)
  refine construct (allocate bounds raw rfl ?_ ?_) len ?_
  · intro i hi
    refine at_byte unique ?_ i hi
    intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inl (.inr hp))
  · apply stored unique
    intro p hp
    exact List.mem_append.mpr (.inr hp)
  · have prog : Stored (install m (P517.init c b)) b.base b.words := by
      apply stored unique
      intro p hp
      simp only [P517.init,List.mem_append]
      exact .inl (.inr hp)
    exact P515.read prog

theorem retryCaller {u a : Row} {rs : List Row} {b : Buffer} {c : Call} {xs : Writes}
    {M : Type} {g : Guest} {ops : Ops M} (m : Mem 64)
    (h : terminal u a rs = true) (slot : linear (u :: a :: rs) = true)
    (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (bounds : Ranges c b) (safe : Scratch c xs) :
    (∃ t, phase (a :: rs) = .sealedBy t u.src ∧ fills (u :: a :: rs) = [t]) ∧
    EntryPre (install m (P517.init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧
    Sealed b 1 (projectHeap (held b (install (install m (P517.init c b)) xs))) := by
  obtain ⟨_,_,_,p,run,read⟩ := observed h
  have ok := h
  simp only [terminal,Bool.and_eq_true_iff,beq_iff_eq] at ok
  exact ⟨singleOwner slot ok.1.1.2,caller517 hl hw size run u.tid read bounds
    (distinct bounds hl.2.2.2.1) (scratchSteps bounds safe)⟩

-- Model only the tracked program allocation. Generation numbers are
-- supplied by the allocation history, never inferred from an address.
def initial (id : Nat) (m : Mem 64) : World := ⟨m,fun _ => none,fun _ => 0,id⟩

def Protected (discarded id : Nat) (b : Buffer) (m : Mem 64) : Prop :=
  ∀ p : Pointer, region b p.addr →
    (borrow (initial id m) b m).owner p.addr = some id ∧
    (borrow (initial id m) b m).owner p.addr ≠ some discarded ∧
    ¬ writeOK (borrow (initial id m) b m) p

theorem protectedLoan {discarded id : Nat} (lt : discarded < id)
    (b : Buffer) (m : Mem 64) : Protected discarded id b m := by
  have freshAlloc : Fresh (initial id m) b :=
    ⟨by change id ≠ 0; omega,fun _ => by simp [initial],fun _ _ => rfl⟩
  intro p hp
  have own : (borrow (initial id m) b m).owner p.addr = some id :=
    (P513.owner freshAlloc).mpr hp
  exact ⟨own,fun h => (Nat.ne_of_lt lt) (Option.some.inj (h.symm.trans own)),shared freshAlloc hp⟩

#print axioms protectedLoan
#print axioms failedClosed
#print axioms conservation
#print axioms noFillOnFailure
#print axioms singleOwner
#print axioms image
#print axioms retryCaller
end P520
