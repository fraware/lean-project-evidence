import Coherence532
import Sources531
namespace Observation532
open Translate529 Coherence532 Sources531

-- The pinned sites use acquire loads, weak CAS (acquire failure),
-- acquire claim, relaxed queue update, and release swap.
structure Input where
  ids : List Nat
  log : Nat → Obs
  fromId : Nat → Option Nat
  mo : List Nat
  before : Nat → Nat → Prop

def classify : Kind → Op
  | .load => .load
  | .cas a b won =>
    if b = a + 4 then (if won then .enqueue else .failedQueue)
    else (if won then .claim else .failedClaim)
  | .swap b => if b = 0 then .publish else .unwind

def changes : Kind → Bool
  | .load => false
  | .cas _ _ won => won
  | .swap _ => true

def output : Kind → Nat
  | .load => 0
  | .cas _ b _ | .swap b => b

def allowed (seen : Nat) : Kind → Prop
  | .load => True
  | .cas a b won =>
    (won = true → seen = a) ∧
    ((a = 1 ∨ a = 2 ∨ a = 3) ∧ b = a + 4 ∨
     (a = 2 ∨ a = 3 ∨ a = 6 ∨ a = 7) ∧ b = (if a < 4 then 1 else 5))
  | .swap b => (seen = 1 ∨ seen = 5) ∧ (b = 0 ∨ b = 2)

theorem site {seen : Nat} {k : Kind} (h : allowed seen k) :
    guard seen (classify k) ∧
    (changes k = true → output k = result seen (classify k)) := by
  cases k with
  | load => simp [classify,Translate529.guard,changes]
  | cas a b won =>
    cases won <;> by_cases q : b = a + 4 <;>
      simp [allowed,classify,changes,output,result,Translate529.guard,q] at * <;> grind
  | swap b =>
    by_cases q : b = 0 <;> simp [allowed,classify,changes,output,result,Translate529.guard,q] at * <;> grind

@[simp] theorem modifying (k : Kind) : writes (classify k) = changes k := by
  cases k with
  | load => rfl
  | cas a b won => cases won <;> simp [classify,changes] <;> split <;> rfl
  | swap b => simp [classify,changes]; split <;> rfl

def occurrence (a : Input) (i : Nat) : Occ :=
  ⟨i,(a.log i).tid,a.fromId i,classify (a.log i).kind⟩

def model (a : Input) : Model :=
  ⟨a.ids.map (occurrence a),a.mo,fun i => output (a.log i).kind,
    fun x y => ∃ i j, x = occurrence a i ∧ y = occurrence a j ∧ a.before i j⟩

def pos (a : Input) (src : Option Nat) := index (model a) src

structure Laws (a : Input) : Prop where
  unique : a.ids.Nodup
  total : a.mo.Nodup
  domain : ∀ i, i ∈ a.mo ↔ i ∈ a.ids ∧ changes (a.log i).kind = true
  read : ∀ i ∈ a.ids, ∀ w, a.fromId i = some w → w ∈ a.mo
  observed : ∀ i ∈ a.ids, (a.log i).seen =
    ((a.fromId i).map (fun w => output (a.log w).kind)).getD 3
  rmw : ∀ i ∈ a.ids, changes (a.log i).kind = true →
    a.mo[pos a (a.fromId i)]? = some i
  calls : ∀ i ∈ a.ids, allowed (a.log i).seen (a.log i).kind
  po : ∀ i ∈ a.ids, ∀ j ∈ a.ids, (a.log i).tid = (a.log j).tid → i < j → a.before i j
  rr : ∀ i j, a.before i j → pos a (a.fromId i) ≤ pos a (a.fromId j)
  wr : ∀ i j, a.before i j → changes (a.log i).kind = true →
    pos a (some i) ≤ pos a (a.fromId j)

variable {a : Input}

theorem seen (h : Laws a) {i : Nat} (hi : i ∈ a.ids) :
    value (model a) (pos a (a.fromId i)) = (a.log i).seen := by
  rw [h.observed i hi]
  cases e : a.fromId i with
  | none => rfl
  | some w =>
    have mem := h.read i hi w e
    have lookup : a.mo[a.mo.idxOf w]? = some w := by
      exact List.getElem?_eq_some_iff.mpr ⟨List.idxOf_lt_length_iff.mpr mem,
        List.getElem_idxOf (List.idxOf_lt_length_iff.mpr mem)⟩
    simp [pos,index,value,model,lookup]

theorem permitted (h : Laws a) : Permitted (model a) := by
  constructor
  · simpa [model,occurrence,Function.comp_def] using h.unique
  · exact h.total
  · intro id
    change id ∈ a.mo ↔ _
    rw [h.domain]
    constructor
    · rintro ⟨mem,w⟩
      exact ⟨occurrence a id,List.mem_map.mpr ⟨id,mem,rfl⟩,by simpa [occurrence] using w,rfl⟩
    · rintro ⟨x,hx,w,rfl⟩
      obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
      exact ⟨hi,by simpa [occurrence] using w⟩
  · intro x hx w e
    obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
    exact h.read i hi w e
  · intro x hx mod
    obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
    exact h.rmw i hi (by simpa [occurrence] using mod)
  · intro x hx mod
    obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
    have out := (site (h.calls i hi)).2 (by simpa [occurrence] using mod)
    rw [← seen h hi] at out
    exact out
  · intro x hx
    obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
    have g := (site (h.calls i hi)).1
    rw [← seen h hi] at g
    exact g
  · intro x hx y hy
    obtain ⟨i,hi,rfl⟩ := List.mem_map.mp hx
    obtain ⟨j,hj,rfl⟩ := List.mem_map.mp hy
    intro same earlier
    exact ⟨i,j,rfl,rfl,h.po i hi j hj same earlier⟩
  · intro x y hb
    obtain ⟨i,j,rfl,rfl,order⟩ := hb
    exact h.rr i j order
  · intro x y hb mod
    obtain ⟨i,j,rfl,rfl,order⟩ := hb
    exact h.wr i j order (by simpa [occurrence] using mod)

theorem graph (h : Laws a) :
    Visibility528.Execution (((model a).events.map (lower (model a))).map
      (emit (value (model a)))) := projection (permitted h)

#print axioms site
#print axioms modifying
#print axioms seen
#print axioms permitted
#print axioms graph
end Observation532
