import Arena516
import Std.Data.ExtHashMap.Lemmas
namespace P517
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516

abbrev Addr := BitVec 64
abbrev Writes := List (Addr × UInt8)

-- Each initialized byte has one writer. Padding and unused capacity
-- remain whatever the supplied initial memory contained.
def install (m : Mem 64) : Writes → Mem 64
  | [] => m
  | (a,v) :: xs => (install m xs).insert a v

def bytes (base : Addr) (bs : List UInt8) : Writes :=
  (List.range bs.length).map fun i => (base + BitVec.ofNat 64 i, bs[i]?.getD 0)

def words (base : UInt64) (ws : List UInt64) : Writes :=
  (List.range ws.length).flatMap fun i =>
    bytes (wd base i).toBitVec (octets (ws[i]?.getD 0))

def init (c : Call) (b : Buffer) : Writes :=
  words c.ctx (ten c b) ++ bytes c.proof.addr.toBitVec c.bytes ++
  words b.base b.words ++ words c.scratch.addr (List.replicate c.count.toNat 0)

variable {m : Mem 64} {xs : Writes} {a : Addr} {v : UInt8}

theorem written (unique : (xs.map Prod.fst).Nodup) (h : (a,v) ∈ xs) :
    (install m xs).get? a = some v := by
  induction xs with
  | nil => contradiction
  | cons p rest ih =>
    obtain ⟨k,w⟩ := p
    rw [List.map_cons, List.nodup_cons] at unique
    rcases List.mem_cons.mp h with he | hr
    · cases he
      simp [install]
    · have ne : k ≠ a := by
        intro e
        subst k
        exact unique.1 (List.mem_map.mpr ⟨_,hr,rfl⟩)
      simpa [install,Std.ExtHashMap.getElem?_insert,ne] using ih unique.2 hr

theorem at_byte {bs : List UInt8}
    (unique : (xs.map Prod.fst).Nodup) (inside : ∀ p ∈ bytes a bs, p ∈ xs)
    (i : Nat) (hi : i < bs.length) :
    (install m xs).get? (a + BitVec.ofNat 64 i) = some bs[i] := by
  apply written unique
  apply inside
  exact List.mem_map.mpr ⟨i,List.mem_range.mpr hi,by simp [hi]⟩

theorem read_all {bs : List UInt8}
    (unique : (xs.map Prod.fst).Nodup) (inside : ∀ p ∈ bytes a bs, p ∈ xs) :
    (install m xs).loadBytes a bs.length = some bs := by
  unfold Mem.loadBytes
  have h : (List.range bs.length).map (fun i =>
      (install m xs).get? (a + BitVec.ofNat 64 i)) = bs.map some := by
    apply List.ext_getElem
    · simp
    · intro i hi _
      have lt : i < bs.length := by simpa using hi
      simpa only [List.getElem_map,List.getElem_range] using
        (at_byte (m := m) unique inside i lt)
  rw [h]
  clear inside h
  induction bs with
  | nil => rfl
  | cons x ys ih =>
    simp [List.mapM_cons,ih]

theorem stored {base : UInt64} {ws : List UInt64}
    (unique : (xs.map Prod.fst).Nodup) (inside : ∀ p ∈ words base ws, p ∈ xs) :
    Stored (install m xs) base ws := by
  intro i hi
  have part : ∀ p ∈ bytes (wd base i).toBitVec (octets ws[i]), p ∈ xs := by
    intro p hp
    apply inside
    exact List.mem_flatMap.mpr ⟨i,List.mem_range.mpr hi,by simpa [hi] using hp⟩
  exact read_all unique part

variable {M : Type} {g : Guest} {ops : Ops M} {b : Buffer} {c : Call}
  {events : List Rmw} {x : Nat} {tickets : List Nat} {w : Rmw} {z : World}

theorem initialized_entry (hl : Layout g b) (hw : b.words = P511.prepare ops g.code)
    (size : g.code.length ≤ 2^34) (execution : Exec events x tickets)
    (rf : w ∈ events) (seen : w.new = 0)
    (readerId : Nat) (bounds : Ranges c b) (unique : ((init c b).map Prod.fst).Nodup)
    (body : Steps (borrow (startWorld (install m (init c b))) b (install m (init c b))) z) :
    EntryPre (install m (init c b)) c.ctx (areas c b) c.bytes b.words c.pub ∧
    b.words = NativeVm.Model.prepare g.code ∧ Sealed b 1 (projectHeap z) := by
  have sh : Stored (install m (init c b)) c.ctx (ten c b) := by
    apply stored unique
    intro p hp
    simp only [init,List.mem_append]
    exact .inl (.inl (.inl hp))
  have raw : Raw (install m (init c b)) c.ctx ((ten c b).map octets) := by
    intro i hi
    rw [List.getElem_map]
    exact sh i (by simpa using hi)
  refine entry516 hl hw size execution rf seen readerId bounds raw rfl ?_ ?_ ?_ body
  · intro i hi
    refine at_byte unique ?_ i hi
    intro p hp
    simp only [init,List.mem_append]
    exact .inl (.inl (.inr hp))
  · apply stored unique
    intro p hp
    exact List.mem_append.mpr (.inr hp)
  · apply stored unique
    intro p hp
    simp only [init,List.mem_append]
    exact .inl (.inr hp)

#print axioms written
#print axioms at_byte
#print axioms read_all
#print axioms stored
#print axioms initialized_entry
end P517
