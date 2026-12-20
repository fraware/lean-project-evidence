import StableSort

/- Data-level semantics of native chunking and serialization. -/
namespace P53
open NativeVm.Model
open P52 (Entry Stable freq)

def pack (xs : List UInt64) : UInt64 :=
  xs.reverse.foldl (fun w p => (w <<< 16) ||| p) 0

def value : List UInt64 → Nat
  | [] => 0
  | p :: ps => value ps * 65536 + p.toNat

def Fits16 (xs : List UInt64) : Prop := ∀ p ∈ xs, p.toNat < 2 ^ 16

theorem pack_ref (xs : List UInt64) :
    pack xs = packPositions (xs.map UInt64.toNat) := by
  simp only [pack, packPositions, List.foldl_reverse, List.foldr_map]
  have cast (x : UInt64) : x.toNat.toUInt64 = x := UInt64.ofNat_toNat
  simp only [cast]

theorem value_bound (xs : List UInt64) (h : Fits16 xs) :
    value xs < 65536 ^ xs.length := by
  induction xs with
  | nil => decide
  | cons p ps ih =>
    have hp := h p List.mem_cons_self
    have ht := ih (fun q hq => h q (List.mem_cons_of_mem p hq))
    rw [value, List.length_cons, Nat.pow_succ]
    omega

private theorem pack_cons (p : UInt64) (ps : List UInt64) :
    pack (p :: ps) = (pack ps <<< 16) ||| p := by
  simp only [pack, List.foldl_reverse, List.foldr_cons]

theorem pack_exact (xs : List UInt64) (len : xs.length ≤ 4) (h : Fits16 xs) :
    (pack xs).toNat = value xs := by
  induction xs with
  | nil => rfl
  | cons p ps ih =>
    have hp := h p List.mem_cons_self
    have ht : Fits16 ps := fun q hq => h q (List.mem_cons_of_mem p hq)
    have hl : ps.length ≤ 3 := by simp only [List.length_cons] at len; omega
    have hb : value ps < 65536 ^ 3 :=
      Nat.lt_of_lt_of_le (value_bound ps ht) (Nat.pow_le_pow_right (by decide) hl)
    rw [pack_cons, UInt64.toNat_or, UInt64.toNat_shiftLeft, ih (by omega) ht]
    change ((value ps <<< 16) % (2 ^ 64) ||| p.toNat) = _
    have fit : value ps <<< 16 < 2 ^ 64 := by rw [Nat.shiftLeft_eq]; omega
    rw [Nat.mod_eq_of_lt fit, ← Nat.shiftLeft_add_eq_or_of_lt hp, Nat.shiftLeft_eq, value]

/-- The caller supplies the true lane count, including a partial last word. -/
def read : Nat → UInt64 → List UInt64
  | 0, _ => []
  | n + 1, w => (w &&& 0xffff) :: read n (w >>> 16)

theorem read_pack (xs : List UInt64) (len : xs.length ≤ 4) (h : Fits16 xs) :
    read xs.length (pack xs) = xs := by
  induction xs with
  | nil => rfl
  | cons p ps ih =>
    have hp := h p List.mem_cons_self
    have ht : Fits16 ps := fun q hq => h q (List.mem_cons_of_mem p hq)
    have hl : ps.length ≤ 4 := by simp only [List.length_cons] at len; omega
    have lo : pack (p :: ps) &&& 0xffff = p := by
      apply UInt64.toNat_inj.mp
      rw [UInt64.toNat_and, pack_exact _ len h]
      change value (p :: ps) &&& (2 ^ 16 - 1) = p.toNat
      rw [Nat.and_two_pow_sub_one_eq_mod, value]
      omega
    have hi : pack (p :: ps) >>> 16 = pack ps := by
      apply UInt64.toNat_inj.mp
      rw [UInt64.toNat_shiftRight, pack_exact _ len h, pack_exact ps hl ht]
      change value (p :: ps) >>> 16 = value ps
      rw [Nat.shiftRight_eq_div_pow, value]
      omega
    rw [List.length_cons, read, lo, hi, ih hl ht]

/-- A positive chunk size encoded as its predecessor to rule out zero. -/
def slices {α : Type} (k : Nat) : List α → List (List α)
  | [] => []
  | x :: xs =>
    let pair := xs.splitAt k
    (x :: pair.1) :: slices k pair.2
termination_by xs => xs.length
decreasing_by simp only [List.splitAt_eq, List.length_drop, List.length_cons]; omega

theorem slices_eq {α : Type} (k : Nat) (xs : List α) :
    slices k xs = chunksOf (k+1) xs := by
  cases xs with
  | nil => rw [chunksOf]; simp [slices]
  | cons x xs =>
    rw [slices, chunksOf]
    simp only [List.splitAt_eq, Nat.succ_ne_zero, List.cons_ne_nil, or_self, ↓reduceDIte,
      List.take_succ_cons, List.drop_succ_cons, slices_eq k (xs.drop k)]
termination_by xs.length
decreasing_by simp only [List.length_drop, List.length_cons]; omega

def encode (ps : List UInt64) := (slices 3 ps).map pack

def decode : Nat → List UInt64 → List UInt64
  | _, [] => []
  | n, w :: ws => read (min 4 n) w ++ decode (n-4) ws

theorem stream_roundtrip (ps : List UInt64) (h : Fits16 ps) :
    decode ps.length (encode ps) = ps := by
  unfold encode
  rw [slices_eq, chunksOf]
  split
  · have : ps = [] := by simp_all
    subst ps
    rfl
  · have ht : Fits16 (ps.take 4) := fun p hp => h p (List.mem_of_mem_take hp)
    have hd : Fits16 (ps.drop 4) := fun p hp => h p (List.mem_of_mem_drop hp)
    have ih := stream_roundtrip (ps.drop 4) hd
    rw [encode, slices_eq, List.length_drop] at ih
    have hw := read_pack (ps.take 4) (by rw [List.length_take]; exact Nat.min_le_left _ _) ht
    rw [List.length_take] at hw
    rw [List.map_cons, decode, hw, ih, List.take_append_drop]
termination_by ps.length
decreasing_by
  simp only [List.length_drop]
  have : ps ≠ [] := by intro e; subst ps; simp_all
  have := List.length_pos_iff.mpr this
  omega

private theorem chunks_map (ps : List UInt64) :
    chunksOf 4 (ps.map UInt64.toNat) =
      (chunksOf 4 ps).map (List.map UInt64.toNat) := by
  conv => lhs; rw [chunksOf]
  conv => rhs; rw [chunksOf]
  by_cases e : ps = []
  · simp [e]
  · simp only [List.map_eq_nil_iff, e, Nat.succ_ne_zero, or_self, ↓reduceDIte,
      List.map_cons, List.map_take]
    rw [← List.map_drop, chunks_map (ps.drop 4)]
termination_by ps.length
decreasing_by
  simp only [List.length_drop]
  have := List.length_pos_iff.mpr e
  omega

theorem encode_eq (ps : List UInt64) :
    encode ps = (chunksOf packedPositions (ps.map UInt64.toNat)).map packPositions := by
  rw [encode, slices_eq, packedPositions, chunks_map, List.map_map]
  exact List.map_congr_left (fun p _ => pack_ref p)

/-- The list of positions of a real entry is bounded by the local block.
    The sort contract transports this fact by permutation. -/
theorem entry_bounds (xs : List UInt64) (len : xs.length ≤ 8192)
    (ys : List Entry) (hs : Stable freq (P51.collect xs).toList ys)
    (e : Entry) (he : e ∈ ys) : Fits16 e.2 ∧ e.2.length ≤ xs.length := by
  have hm := hs.perm.mem_iff.mp he
  rw [P51.grouping, P51.entries] at hm
  obtain ⟨k, _, rfl⟩ := List.mem_map.mp hm
  constructor
  · intro p hp
    obtain ⟨row, hr, rfl⟩ := List.mem_map.mp hp
    obtain ⟨hb, hc⟩ := P51.position_fits xs len row (List.mem_filter.mp hr).1
    rw [hc]
    exact hb
  · simp only [List.length_map]
    exact Nat.le_trans (List.length_filter_le _ _) (by simp)

theorem entry_roundtrip (xs : List UInt64) (len : xs.length ≤ 8192)
    (ys : List Entry) (hs : Stable freq (P51.collect xs).toList ys)
    (e : Entry) (he : e ∈ ys) :
    decode e.2.length.toUInt64.toNat (encode e.2) = e.2 := by
  obtain ⟨fit, bound⟩ := entry_bounds xs len ys hs e he
  have cast : e.2.length.toUInt64.toNat = e.2.length := by
    exact UInt64.toNat_ofNat_of_lt' (by change e.2.length < 2 ^ 64; omega)
  rw [cast, stream_roundtrip _ fit]

theorem member_count_exact (xs : List UInt64) (len : xs.length ≤ 8192)
    (ys : List Entry) (hs : Stable freq (P51.collect xs).toList ys) :
    ys.length.toUInt64.toNat = ys.length := by
  have h : (P51.collect xs).keys.length ≤ xs.length :=
    Std.TreeMap.nodup_keys.length_le_of_subset (fun k hk => ((P51.domain xs k).mp hk).1)
  rw [← Std.TreeMap.map_fst_toList_eq_keys, List.length_map, ← hs.perm.length_eq] at h
  exact UInt64.toNat_ofNat_of_lt' (by change ys.length < 2 ^ 64; omega)

def emit (e : Entry) := e.1 :: e.2.length.toUInt64 :: encode e.2

def block (sort : List Entry → List Entry) (xs : List UInt64) :=
  let es := sort (P51.collect xs).toList
  es.length.toUInt64 :: es.flatMap emit

theorem block_eq (sort : List Entry → List Entry) (xs : List UInt64) :
    block sort xs = P52.words sort xs := by
  simp only [block, P52.words, List.length_map, List.flatMap_map]
  congr 1
  apply congrArg (fun f => List.flatMap f (sort (P51.collect xs).toList))
  funext e
  simp [P51.decode, emit, encode_eq]

def prepareWith (sort : List Entry → List Entry) (xs : List UInt64) :=
  (fiatShamirIv xs.toArray).toList ++ xs.length.toUInt64 ::
    (slices 8191 xs).flatMap (block sort)

theorem prepare_eq (sort : List Entry → List Entry)
    (hs : ∀ es, Stable freq es (sort es)) (xs : List UInt64) :
    prepareWith sort xs = prepare xs := by
  rw [prepareWith, slices_eq, show block sort = P52.words sort from funext (block_eq sort)]
  exact P52.prepared_eq sort hs xs

def candidate := prepareWith (fun es => es.mergeSort (fun a b => freq a ≤ freq b))

theorem candidate_eq (xs : List UInt64) : candidate xs = prepare xs :=
  prepare_eq _ (P52.reference_stable freq) xs

theorem packed_length (ps : List UInt64) :
    (encode ps).length = (ps.length + 3) / 4 := by
  rw [encode, slices_eq, List.length_map, chunksOf]
  split
  · have : ps = [] := by simp_all
    subst ps
    rfl
  · have ih := packed_length (ps.drop 4)
    rw [encode, slices_eq, List.length_map, List.length_drop] at ih
    have : ps ≠ [] := by intro e; subst ps; simp_all
    have := List.length_pos_iff.mpr this
    change (chunksOf 4 (ps.drop 4)).length + 1 = _
    rw [ih]
    omega
termination_by ps.length
decreasing_by
  simp only [List.length_drop]
  have : ps ≠ [] := by intro e; subst ps; simp_all
  have := List.length_pos_iff.mpr this
  omega

theorem raw_count_exact (xs : List UInt64) (h : xs.length < 2 ^ 64) :
    xs.length.toUInt64.toNat = xs.length :=
  UInt64.toNat_ofNat_of_lt' h

/-- Count metadata distinguishes a single zero from two zero lanes. -/
theorem count_needed :
    pack [0] = pack [0,0] ∧ ([0] : List UInt64) ≠ [0,0] := by decide

theorem local_offset (xs : List UInt64) (len : xs.length ≤ 8192)
    (ys : List Entry) (hs : Stable freq (P51.collect xs).toList ys)
    (e : Entry) (he : e ∈ ys) (p : UInt64) (hp : p ∈ e.2) :
    p.toNat < xs.length ∧ p.toNat < 8192 := by
  have hm := hs.perm.mem_iff.mp he
  rw [P51.grouping, P51.entries] at hm
  obtain ⟨k, _, rfl⟩ := List.mem_map.mp hm
  obtain ⟨⟨a, i⟩, hr, rfl⟩ := List.mem_map.mp hp
  have hz := (List.mem_filter.mp hr).1
  have hi := (List.mem_zipIdx hz).2.1
  rw [(P51.position_fits xs len (a,i) hz).2]
  change i < xs.length ∧ i < 8192
  omega

end P53
#print axioms P53.pack_ref
#print axioms P53.value_bound
#print axioms P53.pack_exact
#print axioms P53.read_pack
#print axioms P53.slices_eq
#print axioms P53.stream_roundtrip
#print axioms P53.encode_eq
#print axioms P53.entry_bounds
#print axioms P53.entry_roundtrip
#print axioms P53.member_count_exact
#print axioms P53.block_eq
#print axioms P53.prepare_eq
#print axioms P53.candidate_eq
#print axioms P53.packed_length
#print axioms P53.raw_count_exact
#print axioms P53.count_needed
#print axioms P53.local_offset
