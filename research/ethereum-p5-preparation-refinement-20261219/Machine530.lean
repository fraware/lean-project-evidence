import Ledger529
namespace Machine530
open Translate529
set_option maxHeartbeats 3000000

-- Serialization order lists successful RMWs in MO order. Non-modifying
-- operations may read earlier writes, identified by occurrence (0 = init).
structure State where
  rows : List Action
  tip : Nat
  val : Nat → Nat
  ranked : Ranked rows val
  bound : ∀ a ∈ rows, rankAfter a ≤ tip

def empty : State :=
  ⟨[],0,fun _ => 3,by constructor <;> simp,by simp⟩

def update (s : State) (x : Action) (n : Nat) :=
  if n = s.tip + 1 ∧ writes x.op = true then result (s.val x.rank) x.op else s.val n

def advance (s : State) (x : Action)
    (fresh : ∀ a ∈ s.rows, a.stamp < x.stamp)
    (source : x.rank = 0 ∨ ∃ a ∈ s.rows, writes a.op = true ∧ rankAfter a = x.rank)
    (coh : ∀ a ∈ s.rows, a.thread = x.thread → rankAfter a ≤ x.rank)
    (legal : Translate529.guard (s.val x.rank) x.op)
    (last : writes x.op = true → x.rank = s.tip) : State := by
  have within : x.rank ≤ s.tip := by
    rcases source with z | ⟨a,ha,_,eq⟩
    · omega
    · exact eq ▸ s.bound a ha
  have same (i : Nat) (h : i ≤ s.tip) : update s x i = s.val i := by
    simp [update,show i ≠ s.tip + 1 by omega]
  have prior (a : Action) (ha : a ∈ s.rows) : a.rank ≤ s.tip :=
    Nat.le_trans (Nat.le_add_right _ _) (s.bound a ha)
  have succ (w : writes x.op = true) : rankAfter x = s.tip + 1 := by
    simp [rankAfter,w,last w]
  refine ⟨x :: s.rows, if writes x.op then s.tip + 1 else s.tip,update s x,?_,?_⟩
  · constructor
    · exact (same 0 (Nat.zero_le _)).trans s.ranked.initial
    · rw [List.map_cons,List.nodup_cons]
      refine ⟨?_,s.ranked.ids⟩
      intro h
      obtain ⟨a,ha,eq⟩ := List.mem_map.mp h
      exact (Nat.ne_of_lt (fresh a ha)) eq
    · rw [List.filter_cons]
      split
      · next w =>
        rw [List.map_cons,List.nodup_cons]
        refine ⟨?_,s.ranked.unique⟩
        intro h
        obtain ⟨a,ha,eq⟩ := List.mem_map.mp h
        have le := s.bound a (List.mem_filter.mp ha).1
        rw [succ w] at eq
        omega
      · exact s.ranked.unique
    · intro a ha
      have old : a.rank = 0 ∨ ∃ b ∈ s.rows, writes b.op = true ∧ rankAfter b = a.rank := by
        rcases List.mem_cons.mp ha with rfl | h
        · exact source
        · exact s.ranked.predecessor _ h
      rcases old with z | ⟨b,hb,w,eq⟩
      · exact Or.inl z
      · exact Or.inr ⟨b,List.mem_cons_of_mem _ hb,w,eq⟩
    · intro a ha w
      rcases List.mem_cons.mp ha with eq | h
      · subst a
        rw [succ w,same _ within]
        simp [update,w]
      · rw [same _ (s.bound _ h),same _ (prior _ h)]
        exact s.ranked.step a h w
    · intro a ha
      rcases List.mem_cons.mp ha with eq | h
      · subst a
        rwa [same _ within]
      · rw [same _ (prior _ h)]
        exact s.ranked.legal a h
    · intro a ha b hb thread time
      rcases List.mem_cons.mp ha with ea | ma <;> rcases List.mem_cons.mp hb with eb | mb
      · subst a; subst b; omega
      · subst a; have := fresh b mb; omega
      · subst b; exact coh a ma thread
      · exact s.ranked.localRank a ma b mb thread time
  · intro a ha
    rcases List.mem_cons.mp ha with eq | h
    · subst a
      split
      · next w => exact Nat.le_of_eq (succ w)
      · next w => simpa [rankAfter,w] using within
    · have := s.bound a h
      split <;> omega

inductive Primitive where
  | load (fromId : Nat)
  | cas (expected desired : Nat) (won : Bool) (fromId : Nat)
  | swap (desired : Nat)

-- Resolve a named modification, never search by the numeric value read.
def resolve (s : State) (id : Nat) : Option Nat :=
  if id = 0 then some 0
  else (s.rows.find? fun a => a.stamp == id && writes a.op).map rankAfter

def decode (s : State) (t : Nat) : Primitive → Option (Nat × Op)
  | .load id => (resolve s id).map fun n => (n,.load)
  | .swap value =>
    if (s.rows.find? (fun a => writes a.op && a.op != .enqueue)).map Action.thread != some t
    then none
    else if value = 0 then some (s.tip,.publish)
    else if value = 2 then some (s.tip,.unwind) else none
  | .cas expected desired won id => do
    let n ← resolve s id
    let op ← if Translate529.guard expected .claim ∧ desired = result expected .claim then some Op.claim
      else if Translate529.guard expected .enqueue ∧ desired = result expected .enqueue then some Op.enqueue
      else none
    if won then
      if s.val n = expected then some (n,op) else none
    else some (n,if op == .claim then .failedClaim else .failedQueue)

def tick (s : State) (stamp thread : Nat) (p : Primitive) : Option State := do
  let (rank,op) ← decode s thread p
  let x : Action := ⟨stamp,thread,rank,op⟩
  if stamp = 0 then none
  else if f : ∀ a ∈ s.rows, a.stamp < x.stamp then
    if h : x.rank = 0 ∨ ∃ a ∈ s.rows, writes a.op = true ∧ rankAfter a = x.rank then
      if c : ∀ a ∈ s.rows, a.thread = x.thread → rankAfter a ≤ x.rank then
        if g : Translate529.guard (s.val x.rank) x.op then
          if l : writes x.op = true → x.rank = s.tip then some (advance s x f h c g l)
          else none
        else none
      else none
    else none
  else none

abbrev Input := Nat × Nat × Primitive
def run (xs : List Input) := xs.foldlM (fun s i => tick s i.1 i.2.1 i.2.2) empty

theorem projection (s : State) :
    Visibility528.Execution (s.rows.map (emit s.val)) := translate s.ranked

def trial : List Input :=
  [(1,5,.cas 3 1 true 0),(2,6,.cas 3 1 false 1),(3,5,.swap 2),
   (4,6,.cas 2 1 true 3),(5,6,.swap 0),(6,7,.load 1),(7,7,.load 5)]

def ranks (xs : List Input) := (run xs).map fun s => s.rows.map Action.rank
theorem controls :
    ranks trial = some [4,1,3,2,1,1,0] ∧
    ranks (trial ++ [(8,7,.load 1)]) = none ∧
    ranks (trial ++ [(8,8,.load 2)]) = none ∧
    ranks (trial ++ [(8,8,.cas 2 1 true 3)]) = none ∧
    ranks [(1,5,.cas 3 1 true 0),(2,6,.swap 0)] = none := by
  decide +kernel

#print axioms advance
#print axioms projection
#print axioms controls
end Machine530
