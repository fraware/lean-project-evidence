import ResearchBytecode

namespace LeanVM.Arithmetization.Research

open LeanVM.Parameters

/-! Arithmetic model of the two exact compiled shape-test idioms.
The result is independent of CPU execution and does not prove a native
instruction block or the subsequent row loop. -/

private theorem power_even (m : Nat) :
    Nat.isPowerOfTwo (2*m) ↔ Nat.isPowerOfTwo m := by
  constructor
  · rintro ⟨k,h⟩
    cases k with
    | zero => simp at h <;> omega
    | succ k =>
      rw [Nat.pow_succ] at h
      exact ⟨k,by omega⟩
  · rintro ⟨k,h⟩
    exact ⟨k+1,by rw [Nat.pow_succ]; omega⟩

private theorem power_odd (m : Nat) :
    Nat.isPowerOfTwo (2*m+1) ↔ m=0 := by
  constructor
  · rintro ⟨k,h⟩
    cases k with
    | zero => simp at h <;> omega
    | succ k => rw [Nat.pow_succ] at h; omega
  · rintro rfl
    exact ⟨0,rfl⟩

private theorem xor_even (m : Nat) (hm : 0 < m) :
    2*m-1 < ((2*m) ^^^ (2*m-1)) ↔ m-1 < (m ^^^ (m-1)) := by
  have hd : ((2*m) ^^^ (2*m-1))/2 = m ^^^ (m-1) := by
    rw [Nat.xor_div_two]
    have h1 : (2*m)/2 = m := by omega
    have h2 : (2*m-1)/2 = m-1 := by omega
    rw [h1,h2]
  have hr : ((2*m) ^^^ (2*m-1))%2=1 := Nat.xor_mod_two_eq_one.mpr (by omega)
  omega

private theorem xor_odd (m : Nat) :
    2*m < ((2*m+1) ^^^ (2*m)) ↔ m=0 := by
  have hd : ((2*m+1) ^^^ (2*m))/2=0 := by
    rw [Nat.xor_div_two]
    have h1 : (2*m+1)/2=m := by omega
    have h2 : (2*m)/2=m := by omega
    rw [h1,h2,Nat.xor_self]
  have hr : ((2*m+1) ^^^ (2*m))%2=1 := Nat.xor_mod_two_eq_one.mpr (by omega)
  omega

/-- The nonzero natural-number form of LLVM's baseline power-of-two test. -/
theorem xor_nat_power (n : Nat) (hn : 0<n) :
    n-1 < (n ^^^ (n-1)) ↔ Nat.isPowerOfTwo n := by
  by_cases he : n%2=0
  · have hm : 0 < n/2 := by omega
    have h : n = 2*(n/2) := by omega
    calc
      n-1 < (n ^^^ (n-1)) ↔ 2*(n/2)-1 < ((2*(n/2)) ^^^ (2*(n/2)-1)) := by
        conv_lhs => rw [h]
      _ ↔ n/2-1 < ((n/2) ^^^ (n/2-1)) := xor_even _ hm
      _ ↔ Nat.isPowerOfTwo (n/2) := xor_nat_power (n/2) hm
      _ ↔ Nat.isPowerOfTwo n := by
        conv_rhs => rw [h]
        exact (power_even _).symm
  · have h : n = 2*(n/2)+1 := by omega
    calc
      n-1 < (n ^^^ (n-1)) ↔ 2*(n/2) < ((2*(n/2)+1) ^^^ (2*(n/2))) := by
        conv_lhs => rw [h]; simp
      _ ↔ n/2=0 := xor_odd _
      _ ↔ Nat.isPowerOfTwo n := by
        conv_rhs => rw [h]
        exact (power_odd _).symm
termination_by n
decreasing_by omega

def baselinePower (n : BitVec 64) : Prop :=
  n-1 < (n ^^^ (n-1))

theorem baselinePower_iff (n : BitVec 64) :
    baselinePower n ↔ Nat.isPowerOfTwo n.toNat := by
  by_cases hn : n.toNat=0
  · have hz : n=0#64 := BitVec.eq_of_toNat_eq hn
    subst n
    have hf : ¬ Nat.isPowerOfTwo 0 := by
      rintro ⟨k,h⟩
      have hp : 0 < (2:Nat)^k := by positivity
      omega
    have hb : ¬ baselinePower 0#64 := by unfold baselinePower; decide +kernel
    simp [hf,hb]
  · have hle : (1#64) ≤ n := by change 1 ≤ n.toNat; omega
    have hsub : (n-1).toNat=n.toNat-1 := BitVec.toNat_sub_of_le hle
    change (n-1).toNat < (n ^^^ (n-1)).toNat ↔ _
    rw [BitVec.toNat_xor,hsub]
    exact xor_nat_power n.toNat (by omega)

private theorem cpop_zero_iff {w : Nat} (x : BitVec w) :
    x.cpop.toNat=0 ↔ x.toNat=0 := by
  induction x with
  | nil => decide +kernel
  | @cons w b x ih =>
    rw [BitVec.toNat_cpop_cons,BitVec.toNat_cons',Nat.shiftLeft_eq]
    cases b
    · simpa using ih
    · have hp : 0 < (2:Nat)^w := by positivity
      simp <;> omega

/-- The population-count power-of-two identity, for arbitrary word widths. -/
theorem cpop_one_iff {w : Nat} (x : BitVec w) :
    x.cpop.toNat=1 ↔ Nat.isPowerOfTwo x.toNat := by
  induction x with
  | nil =>
    have hf : ¬ Nat.isPowerOfTwo 0 := by
      rintro ⟨k,h⟩
      have hp : 0 < (2:Nat)^k := by positivity
      omega
    simp [hf]
  | @cons w b x ih =>
    rw [BitVec.toNat_cpop_cons,BitVec.toNat_cons',Nat.shiftLeft_eq]
    cases b
    · simpa using ih
    · simp only [Bool.toNat_true,Nat.one_mul]
      constructor
      · intro h
        have hx := (cpop_zero_iff x).mp (by omega)
        exact ⟨w,by omega⟩
      · rintro ⟨k,h⟩
        have hxlt := x.isLt
        have hk1 : (2:Nat)^w ≤ 2^k := by omega
        have hk2 : (2:Nat)^k < 2^(w+1) := by rw [Nat.pow_succ]; omega
        have hkw := (Nat.pow_le_pow_iff_right (by decide : 1 < 2)).mp hk1
        have hkw' : k ≤ w := by
          by_contra h'
          have hp : (2:Nat)^(w+1) ≤ 2^k := Nat.pow_le_pow_right (by decide) (by omega)
          omega
        have hk : k=w := by omega
        subst k
        have hx0 : x.toNat=0 := by omega
        have hc := (cpop_zero_iff x).mpr hx0
        omega

def haswellPower (n : BitVec 64) : Prop :=
    n.cpop.setWidth 32 = 1#32

theorem haswellPower_iff (n : BitVec 64) :
    haswellPower n ↔ Nat.isPowerOfTwo n.toNat := by
  have h := BitVec.toNat_cpop_le n
  have he : (n.cpop.setWidth 32).toNat = n.cpop.toNat := by
    simp [BitVec.toNat_setWidth] <;> omega
  rw [← cpop_one_iff]
  constructor
  · intro h
    have hh := congrArg BitVec.toNat h
    change (n.cpop.setWidth 32).toNat = 1 at hh
    omega
  · intro h
    apply BitVec.eq_of_toNat_eq
    change (n.cpop.setWidth 32).toNat = 1
    omega

/-- Low nibble and unsigned cap checks in both compiled profiles. -/
def commonShapeTail (len : BitVec 64) : Prop :=
  len &&& 15#64 = 0#64 ∧ (len >>> (4 : Nat)).toNat < 1073741825

theorem commonShapeTail_iff (len : BitVec 64) :
    commonShapeTail len ↔ len.toNat = 16*(len.toNat/16) ∧ len.toNat/16 ≤ 2^maxLogBytecode := by
  have hn : (len >>> (4 : Nat)).toNat = len.toNat/16 := by
    rw [BitVec.toNat_ushiftRight,Nat.shiftRight_eq_div_pow]
  have hm : (len &&& 15#64).toNat = len.toNat%16 := by
    rw [BitVec.toNat_and]
    change len.toNat &&& (2^4-1) = _
    rw [Nat.and_two_pow_sub_one_eq_mod]
  unfold commonShapeTail
  rw [hn]
  change len &&& 15#64 = 0#64 ∧ len.toNat/16 < 1073741825 ↔
    len.toNat = 16*(len.toNat/16) ∧ len.toNat/16 ≤ 2^30
  constructor
  · rintro ⟨h,hc⟩
    have hh := congrArg BitVec.toNat h
    change (len &&& 15#64).toNat = 0 at hh
    omega
  · rintro ⟨h,hc⟩
    exact ⟨BitVec.eq_of_toNat_eq (by change (len &&& 15#64).toNat=0; omega),by omega⟩

theorem baselineShape_iff (len : BitVec 64) :
    (baselinePower (len >>> (4 : Nat)) ∧ commonShapeTail len) ↔ shapeModel len.toNat := by
  rw [baselinePower_iff,commonShapeTail_iff,BitVec.toNat_ushiftRight,Nat.shiftRight_eq_div_pow]
  rfl

theorem haswellShape_iff (len : BitVec 64) :
    (haswellPower (len >>> (4 : Nat)) ∧ commonShapeTail len) ↔ shapeModel len.toNat := by
  rw [haswellPower_iff,commonShapeTail_iff,BitVec.toNat_ushiftRight,Nat.shiftRight_eq_div_pow]
  rfl

end LeanVM.Arithmetization.Research
#print axioms LeanVM.Arithmetization.Research.xor_nat_power
#print axioms LeanVM.Arithmetization.Research.baselinePower_iff
#print axioms LeanVM.Arithmetization.Research.cpop_one_iff
#print axioms LeanVM.Arithmetization.Research.haswellPower_iff
#print axioms LeanVM.Arithmetization.Research.commonShapeTail_iff
#print axioms LeanVM.Arithmetization.Research.baselineShape_iff
#print axioms LeanVM.Arithmetization.Research.haswellShape_iff
