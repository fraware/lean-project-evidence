import Std
namespace P526

-- Keys distinguish reused storage. Frames carry a separate local namespace.
structure Key where
  allocation : Nat
  epoch : Nat
  deriving DecidableEq

inductive Place where
  | localAt (frame localId : Nat)
  | object (key : Key)
  | field (parent : Place) (index : Nat)
  deriving DecidableEq

def slot (k : Key) := Place.field (.object k) 1

inductive Phase where
  | vacant | writing | ready | shared | retired
  deriving DecidableEq

structure Storage (α : Type) where
  key : Key
  phase : Phase
  source : Option α
  resident : Option α

def fresh {α : Type} (k : Key) (x : α) : Storage α := ⟨k,.vacant,some x,none⟩

def reserve {α : Type} (s : Storage α) (p : Place) : Option (Storage α) :=
  if p = slot s.key ∧ s.phase = .vacant ∧ s.resident.isNone then
    some {s with phase := .writing}
  else none

def write {α : Type} (s : Storage α) (p : Place) : Option (Storage α) := do
  let x ← s.source
  if p = slot s.key ∧ s.phase = .writing ∧ s.resident.isNone then
    some ⟨s.key,.ready,none,some x⟩
  else none

def lend {α : Type} (s : Storage α) (p : Place) : Option (Storage α × α) := do
  let x ← s.resident
  if p = slot s.key ∧ (s.phase = .ready ∨ s.phase = .shared) ∧ s.source.isNone then
    some ({s with phase := .shared},x)
  else none

def retire {α : Type} (s : Storage α) : Option (Storage α) :=
  if s.phase = .ready then some ⟨s.key,.retired,none,none⟩ else none

def publish {α : Type} (k : Key) (p : Place) (x : α) := do
  let a ← reserve (fresh k x) p
  let b ← write a p
  lend b p

def heldSlot {α : Type} (k : Key) (x : α) : Storage α := ⟨k,.shared,none,some x⟩

variable {α : Type}

theorem exactMove (k : Key) (p : Place) (x : α) (s : Storage α) (y : α) :
    publish k p x = some (s,y) ↔ p = slot k ∧ s = heldSlot k x ∧ y = x := by
  by_cases h : p = slot k
  · subst p
    have ok : publish k (slot k) x = some (heldSlot k x,x) := by
      simp [publish,reserve,fresh,write,lend,heldSlot]
    rw [ok]
    constructor
    · intro e
      cases e
      exact ⟨rfl,rfl,rfl⟩
    · rintro ⟨_,rfl,rfl⟩
      rfl
  · simp [publish,reserve,fresh,h]

theorem retained (k : Key) (x : α) (p : Place) :
    retire (heldSlot k x) = none ∧ reserve (heldSlot k x) p = none ∧
    write (heldSlot k x) p = none ∧
    lend (heldSlot k x) (slot k) = some (heldSlot k x,x) := by
  simp [retire,heldSlot,reserve,write,lend]

theorem stale (a old next : Nat) (x : α) (h : old < next) :
    publish ⟨a,next⟩ (slot ⟨a,old⟩) x = none := by
  simp [publish,reserve,fresh,slot,Nat.ne_of_lt h]

theorem beforeWrite (k : Key) (p : Place) (x : α) :
    lend (fresh k x) p = none ∧ write (fresh k x) p = none := by
  simp [fresh,lend,write]

#print axioms exactMove
#print axioms retained
#print axioms stale
#print axioms beforeWrite
end P526
