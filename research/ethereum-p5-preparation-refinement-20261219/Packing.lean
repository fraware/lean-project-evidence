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
  rfl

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
    rfl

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

end P53
#print axioms P53.pack_ref
#print axioms P53.value_bound
#print axioms P53.pack_exact
#print axioms P53.read_pack
#print axioms P53.slices_eq
