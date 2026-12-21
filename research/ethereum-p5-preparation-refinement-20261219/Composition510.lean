import Contract59
import CallerBinding

namespace P510
open NativeRustcVm NativeVm.Transcript

-- Codes 3 and 4 reference the two input words. Other cells are literals.
def rows : List (List Nat) := [[0],[1,4,1,1],[1,3,1,0],[1,3,2,65536],[2,3,1,0,4,1,1],[2,4,1,1,3,1,0]]

def select (a b : UInt64) : Nat :=
  if a = 0 then (if b = 0 then 0 else 1)
  else if b = 0 then 2 else if a = b then 3 else if a < b then 4 else 5

def expand (a b : UInt64) : Nat → UInt64
  | 3 => a
  | 4 => b
  | n => n.toUInt64

def payload (a b : UInt64) :=
  (rows.getD (select a b) []).map (expand a b)

theorem contract (a b : UInt64) : payload a b = P59.payload a b := by
  unfold payload select P59.payload
  split_ifs <;> rfl

theorem pair (a b : UInt64) (out : List UInt64) :
    P58.Returns [a,b] out ↔
      out = (NativeVm.Model.fiatShamirIv #[a,b]).toList ++ 2 :: payload a b := by
  rw [contract, P59.transfer]

-- A published object has stable identity and a disjoint live buffer.
structure Buffer where
  objectAddr : UInt64
  base : UInt64
  capacity : Nat
  words : List UInt64

structure Guest where
  base : UInt64
  code : List UInt64

def Layout (g : Guest) (b : Buffer) : Prop :=
  b.objectAddr ≠ 0 ∧ b.base ≠ 0 ∧ b.base.toNat % 8 = 0 ∧
  b.words.length ≤ b.capacity ∧ b.base.toNat + 8*b.capacity < 2^64 ∧
  (g.base.toNat + 8*g.code.length ≤ b.base.toNat ∨
    b.base.toNat + 8*b.capacity ≤ g.base.toNat)

def Valid (g : Guest) (b : Buffer) : Prop :=
  Layout g b ∧ P58.Returns g.code b.words

-- A serial abstraction of successful publication. An initialized cache
-- always yields the published object, independently of any candidate.
def request (g : Guest) (addr : UInt64) (len : Nat)
    (cache : Option Buffer) (fresh : Buffer) : Option Buffer :=
  if addr = g.base ∧ len = g.code.length then some (cache.getD fresh) else none

theorem reject (g : Guest) (addr : UInt64) (len : Nat)
    (cache : Option Buffer) (fresh : Buffer)
    (h : addr ≠ g.base ∨ len ≠ g.code.length) :
    request g addr len cache fresh = none := by
  rcases h with ha | hl
  · simp [request, ha]
  · simp [request, hl]

theorem publish (g : Guest) (fresh : Buffer) :
    request g g.base g.code.length none fresh = some fresh := by
  simp [request]

theorem reuse (g : Guest) (b fresh : Buffer) :
    request g g.base g.code.length (some b) fresh = some b := by
  simp [request]

theorem invariant (g : Guest) (addr : UInt64) (len : Nat)
    (cache : Option Buffer) (fresh b : Buffer)
    (hc : ∀ old, cache = some old → Valid g old)
    (hf : cache = none → Valid g fresh)
    (hr : request g addr len cache fresh = some b) :
    addr = g.base ∧ len = g.code.length ∧ Valid g b := by
  unfold request at hr
  split at hr
  · next h =>
      refine ⟨h.1, h.2, ?_⟩
      rw [← Option.some.inj hr]
      cases he : cache with
      | none => exact hf he
      | some old => exact hc old he
  · contradiction

theorem entry (g : Guest) (b : Buffer) (hsize : g.code.length ≤ 2^34)
    (hv : Valid g b) (mem : Mem 64) (ctx : UInt64) (areas : NativeVm.Entry.Areas)
    (proof : List UInt8) (observed : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre mem ctx areas proof observed pub)
    (hp : areas.program = b.base) (hl : b.words.length = observed.length)
    (hm : ∀ i (hi : i < b.words.length), wordView mem (wd b.base i) = some b.words[i]) :
    observed = NativeVm.Model.prepare g.code := by
  have observedAt := he.programWords
  rw [hp] at observedAt
  have same := P4CallerBinding.same_range_same_words mem b.base b.words observed hl hm observedAt
  exact same.symm.trans ((P58.execution g.code b.words hsize).mp hv.2)

theorem request_entry (g : Guest) (addr : UInt64) (len : Nat)
    (cache : Option Buffer) (fresh b : Buffer)
    (hc : ∀ old, cache = some old → Valid g old)
    (hf : cache = none → Valid g fresh)
    (hr : request g addr len cache fresh = some b)
    (hsize : g.code.length ≤ 2^34)
    (mem : Mem 64) (ctx : UInt64) (areas : NativeVm.Entry.Areas)
    (proof : List UInt8) (observed : List UInt64) (pub : Vector UInt64 4)
    (he : NativeVm.Entry.EntryPre mem ctx areas proof observed pub)
    (hp : areas.program = b.base) (hl : b.words.length = observed.length)
    (hm : ∀ i (hi : i < b.words.length), wordView mem (wd b.base i) = some b.words[i]) :
    addr = g.base ∧ len = g.code.length ∧ observed = NativeVm.Model.prepare g.code := by
  obtain ⟨ha, hn, hv⟩ := invariant g addr len cache fresh b hc hf hr
  exact ⟨ha, hn, entry g b hsize hv mem ctx areas proof observed pub he hp hl hm⟩

#print axioms request_entry
#print axioms contract
#print axioms pair
#print axioms reject
#print axioms publish
#print axioms reuse
#print axioms invariant
#print axioms entry
end P510
