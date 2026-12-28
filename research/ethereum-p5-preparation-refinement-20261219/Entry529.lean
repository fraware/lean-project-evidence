import Entry528
namespace P529
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- Histories are newest first, matching P517.install. A second write to
-- an address shadows all older writes there, even across allocation reuse.
def latest (a : Addr) : Writes → Option UInt8
  | [] => none
  | (k,w) :: rest => if k = a then some w else latest a rest

def Present (m : Mem 64) (xs : Writes) : Prop :=
  ∀ {a v}, (a,v) ∈ xs → m.get? a = some v

variable {m : Mem 64} {xs : Writes} {a : Addr} {v : UInt8}

theorem selected (h : latest a xs = some v) :
    (install m xs).get? a = some v := by
  induction xs with
  | nil => contradiction
  | cons p rest ih =>
    obtain ⟨k,w⟩ := p
    by_cases eq : k = a
    · subst k
      simp [latest] at h
      simp [install,h]
    · simp [latest,eq] at h
      simpa [install,Std.ExtHashMap.getElem?_insert,eq] using ih h

theorem at_byte {bs : List UInt8}
    (seen : Present m xs) (inside : ∀ p ∈ bytes a bs, p ∈ xs)
    (i : Nat) (hi : i < bs.length) :
    m.get? (a + BitVec.ofNat 64 i) = some bs[i] := by
  apply seen
  apply inside
  exact List.mem_map.mpr ⟨i,List.mem_range.mpr hi,by simp [hi]⟩

theorem read_all {bs : List UInt8}
    (seen : Present m xs) (inside : ∀ p ∈ bytes a bs, p ∈ xs) :
    m.loadBytes a bs.length = some bs := by
  unfold Mem.loadBytes
  have h : (List.range bs.length).map (fun i =>
      m.get? (a + BitVec.ofNat 64 i)) = bs.map some := by
    apply List.ext_getElem
    · simp
    · intro i hi _
      have lt : i < bs.length := by simpa using hi
      simpa only [List.getElem_map,List.getElem_range] using
        (P529.at_byte (m := m) seen inside i lt)
  rw [h]
  clear inside h
  induction bs with
  | nil => rfl
  | cons x ys ih =>
    simp [List.mapM_cons,ih]

theorem stored {base : UInt64} {ws : List UInt64}
    (seen : Present m xs) (inside : ∀ p ∈ words base ws, p ∈ xs) :
    Stored m base ws := by
  intro i hi
  have part : ∀ p ∈ bytes (wd base i).toBitVec (octets ws[i]), p ∈ xs := by
    intro p hp
    apply inside
    exact List.mem_flatMap.mpr ⟨i,List.mem_range.mpr hi,by simpa [hi] using hp⟩
  exact P529.read_all seen part


theorem rawFrom {base : UInt64} {ws : List UInt64}
    (seen : Present m xs) (inside : ∀ p ∈ words base ws, p ∈ xs) :
    Raw m base (ws.map octets) := by
  intro i hi
  rw [List.getElem_map]
  exact P529.stored seen inside i (by simpa using hi)

variable {c : Call} {b : Buffer}

theorem snapshot (bounds : Ranges c b) (seen : Present m (P517.init c b)) :
    P528.Snapshot m c b := by
  refine ⟨bounds,rawFrom seen ?_,?_,rawFrom seen ?_,rawFrom seen ?_⟩
  · intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inl (.inl hp))
  · intro i hi
    refine P529.at_byte seen ?_ i hi
    intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inl (.inr hp))
  · intro p hp
    simp only [P517.init,List.mem_append]
    exact .inl (.inr hp)
  · intro p hp
    exact List.mem_append.mpr (.inr hp)

theorem fromHistory (initial : Mem 64) (bounds : Ranges c b)
    (len : b.words.length ≤ b.capacity)
    (cover : ∀ {p w}, (p,w) ∈ P517.init c b → latest p xs = some w) :
    P528.Snapshot (install initial xs) c b ∧
    P528.Invocation (install initial xs) c b := by
  have observed : Present (install initial xs) (P517.init c b) :=
    fun h => selected (cover h)
  have snap := snapshot bounds observed
  exact ⟨snap,P528.physical snap len⟩

theorem overwrite (p : Addr) (old new : UInt8) (diff : new ≠ old) (tail : Writes) :
    latest p ((p,new) :: (p,old) :: tail) ≠ some old := by
  simp [latest,diff]

#print axioms selected
#print axioms at_byte
#print axioms read_all
#print axioms stored
#print axioms rawFrom
#print axioms snapshot
#print axioms fromHistory
#print axioms overwrite
end P529
