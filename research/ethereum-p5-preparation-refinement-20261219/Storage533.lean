import Borrow532
namespace Storage533
open Borrow532
set_option maxHeartbeats 3000000

abbrev Cells := Nat → Option UInt64
def put (c : Cells) (i : Nat) (v : UInt64) : Cells :=
  fun j => if j = i then some v else c j

-- Writes into fresh storage in index order. Capacity is checked on admission.
def fill (c : Cells) (i : Nat) : List UInt64 → Cells
  | [] => c
  | v::vs => fill (put c i v) (i+1) vs

theorem earlier (xs : List UInt64) (c : Cells) (i j : Nat) (lt : j < i) :
    fill c i xs j = c j := by
  induction xs generalizing c i with
  | nil => rfl
  | cons v vs ih =>
    rw [fill,ih _ _ (by omega)]
    simp [put,Nat.ne_of_lt lt]

theorem contents (xs : List UInt64) (i j : Nat) (c : Cells)
    (fresh : ∀ k ≥ i, c k = none) : fill c i xs (i+j) = xs[j]? := by
  induction xs generalizing i j c with
  | nil => simp [fill,fresh _ (show i+j ≥ i by omega)]
  | cons v vs ih =>
    cases j with
    | zero => simp [fill,earlier vs _ (i+1) i (by omega),put]
    | succ j =>
      rw [fill,show i + j.succ = i+1+j by omega,List.getElem?_cons_succ]
      exact ih _ _ _ (by intro k hk; simp [put,show k ≠ i by omega,fresh k (by omega)])

structure Ptr where
  generation : Nat
  address : Nat

def withAddr (p : Ptr) (addr : Nat) : Ptr := {p with address := addr}

structure Memory where
  heap : Heap
  cells : Nat → Cells

inductive Effect where
  | life (event : Event)
  | write (key base index : Nat) (word : UInt64)

def change (s : Memory) (k : Nat) (c : Cells) : Memory :=
  {s with cells := fun j => if j = k then c else s.cells j}

def advance (s : Memory) : Effect → Option Memory
  | .life e => (tick s.heap e).map fun h =>
    let next := {s with heap := h}
    match e with
    | .alloc _ _ => change next s.heap.ledger.next (fun _ => none)
    | _ => next
  | .write k base i v =>
    if s.heap.ledger.cell k = some base ∧ s.heap.loans k = [] ∧
        8*(i+1) ≤ s.heap.extent k then
      some (change s k (put (s.cells k) i v)) else none

def run (s : Memory) : List Effect → Option Memory
  | [] => some s
  | e::es => (advance s e).bind fun t => run t es

def fetch (s : Memory) (p : Ptr) (key base capacity loan i : Nat) : Option UInt64 :=
  if p.generation = key ∧ p.address = base+8*i ∧ p.address+8 ≤ 2^64 ∧
      base % 8 = 0 ∧ s.heap.ledger.cell key = some base ∧
      s.heap.extent key = capacity ∧ loan ∈ s.heap.loans key ∧ 8*(i+1) ≤ capacity then
    s.cells key i else none

variable {s t : Memory} {k p n id : Nat}

theorem immutable {e : Effect} (h : Holds s.heap k p n id)
    (ok : advance s e = some t) (keep : e ≠ .life (.finish k id)) :
    Holds t.heap k p n id ∧ t.cells k = s.cells k := by
  cases e with
  | life a =>
    cases st : tick s.heap a with
    | none => simp [advance,st] at ok
    | some u =>
      have live := retain h st (by intro eq; subst a; exact keep rfl)
      have ne := Nat.ne_of_lt h.1.1
      cases a <;> simp [advance,st] at ok <;> subst t
      · exact ⟨live,by simp [change,ne]⟩
      all_goals exact ⟨live,rfl⟩
  | write j base i v =>
    simp only [advance] at ok
    split at ok
    · rename_i good
      have ne : k ≠ j := by
        intro eq
        subst j
        have loan := h.2.2.2
        simp [good.2.1] at loan
      cases ok
      exact ⟨h,by simp [change,ne]⟩
    · contradiction

theorem interval {es : List Effect} (h : Holds s.heap k p n id)
    (ok : run s es = some t) (keep : Effect.life (.finish k id) ∉ es) :
    Holds t.heap k p n id ∧ t.cells k = s.cells k := by
  induction es generalizing s with
  | nil => simp [run] at ok; subst t; exact ⟨h,rfl⟩
  | cons e es ih =>
    cases st : advance s e with
    | none => simp [run,st] at ok
    | some u =>
      obtain ⟨live,eq⟩ := immutable h st (by intro he; subst e; simp at keep)
      obtain ⟨last,same⟩ := ih live (by simpa [run,st] using ok)
        (fun h => keep (List.mem_cons_of_mem _ h))
      exact ⟨last,same.trans eq⟩

-- A bulk initialization and shared borrow of a newly allocated generation.
def start (s : Memory) (p n id : Nat) (xs : List UInt64) : Option Memory := do
  let k := s.heap.ledger.next
  let a ← tick s.heap (.alloc p n)
  if 8*xs.length ≤ n then
    let b ← tick a (.borrow k p n id)
    some (change {s with heap := b} k (fill (fun _ => none) 0 xs))
  else none

theorem transport {u : Memory} {es : List Effect} {xs : List UInt64}
    (init : start s p n id xs = some u) (ok : run u es = some t)
    (keep : Effect.life (.finish s.heap.ledger.next id) ∉ es)
    (i : Nat) (within : 8*(i+1) ≤ n) :
    let k := s.heap.ledger.next
    fetch t (withAddr ⟨k,p⟩ (p+8*i)) k p n id i = xs[i]? := by
  cases alloc : tick s.heap (.alloc p n) with
  | none => simp [start,alloc] at init
  | some a =>
    have bounds : p % 8 = 0 ∧ p+n ≤ 2^64 := by
      simp only [tick] at alloc
      split at alloc
      · rename_i good; exact ⟨good.2.2.1,good.2.2.2.2.2.1⟩
      · contradiction
    cases loan : tick a (.borrow s.heap.ledger.next p n id) with
    | none => simp [start,alloc,loan] at init <;> split at init <;> contradiction
    | some b =>
      have live := obtainLoan (create alloc).1 loan
      by_cases fit : 8*xs.length ≤ n
      · simp [start,alloc,loan,fit] at init
        subst u
        obtain ⟨last,eq⟩ := interval (s := change {s with heap := b}
          s.heap.ledger.next (fill (fun _ => none) 0 xs)) live ok keep
        have filled := contents xs 0 i (fun _ => none) (by simp)
        have lim : p+8*i+8 ≤ 2^64 := by omega
        simp only [Nat.zero_add] at filled
        simp [fetch,withAddr,last.2.1,last.2.2.1,last.2.2.2,within,lim,bounds.1,eq,
          change,filled]
      · simp [start,alloc,fit] at init

theorem foreign (q : Ptr) (wrong : q.generation ≠ k) (i : Nat) :
    fetch s (withAddr q (p+8*i)) k p n id i = none := by simp [fetch,withAddr,wrong]

#print axioms earlier
#print axioms contents
#print axioms immutable
#print axioms interval
#print axioms transport
#print axioms foreign
end Storage533
