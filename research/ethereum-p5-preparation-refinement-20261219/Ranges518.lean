import Caller517
namespace P518
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517

def addresses (xs : Writes) : List Nat := xs.map fun p => p.1.toNat

theorem linearBytes (a : Addr) (bs : List UInt8) (fit : a.toNat + bs.length ≤ 2^64) :
    addresses (P517.bytes a bs) = List.range' a.toNat bs.length := by
  unfold addresses P517.bytes
  rw [List.map_map]
  apply List.ext_getElem
  · simp
  · intro i hi _
    have lt : i < bs.length := by simpa using hi
    simp only [List.getElem_map,List.getElem_range,List.getElem_range',Function.comp_apply,
      BitVec.toNat_add,BitVec.toNat_ofNat,Nat.one_mul]
    omega

theorem linearWords (base : UInt64) (ws : List UInt64)
    (fit : base.toNat + 8*ws.length ≤ 2^64) :
    addresses (P517.words base ws) = List.range' base.toNat (8*ws.length) := by
  let f := fun i : Nat =>
    P517.bytes (wd base i).toBitVec (octets (ws[i]?.getD 0))
  suffices h : ∀ n ≤ ws.length, addresses ((List.range n).flatMap f) =
      List.range' base.toNat (8*n) from h _ (Nat.le_refl _)
  intro n
  induction n with
  | zero => intro; rfl
  | succ i ih =>
    intro bound
    have eq : (wd base i).toBitVec.toNat = base.toNat + 8*i := by
      change (base + UInt64.ofNat (8*i)).toNat = _
      rw [UInt64.toNat_add, UInt64.toNat_ofNat']
      omega
    have part : addresses (f i) = List.range' (base.toNat + 8*i) 8 := by
      unfold f
      rw [linearBytes _ _ (by rw [eq]; change base.toNat + 8*i + 8 ≤ 2^64; omega),eq]
      rfl
    rw [List.range_succ,List.flatMap_append,List.flatMap_singleton]
    have app (a b : Writes) : addresses (a ++ b) = addresses a ++ addresses b :=
      List.map_append
    rw [app,ih (by omega),part,List.range'_append_1,Nat.mul_succ]

theorem four {a b c d n k l r : Nat}
    (ab : ApartN a n b k) (ac : ApartN a n c l) (ad : ApartN a n d r)
    (bc : ApartN b k c l) (bd : ApartN b k d r) (cd : ApartN c l d r) :
    (List.range' a n ++ List.range' b k ++ List.range' c l ++ List.range' d r).Nodup := by
  unfold ApartN at *
  simp only [List.nodup_append,List.mem_append,List.mem_range'_1]
  refine ⟨⟨⟨List.nodup_range' 1,List.nodup_range' 1,?_⟩,List.nodup_range' 1,?_⟩,List.nodup_range' 1,?_⟩ <;> intros <;> omega

theorem distinct {c : Call} {b : Buffer} (bounds : Ranges c b) (len : b.words.length ≤ b.capacity) :
    ((P517.init c b).map Prod.fst).Nodup := by
  obtain ⟨_,_,hc,hp,hb,hs,cp,cb,cs,pb,ps,bs⟩ := bounds
  have app (a d : Writes) : addresses (a ++ d) = addresses a ++ addresses d :=
    List.map_append
  have distinctNat : (addresses (P517.init c b)).Nodup := by
    unfold P517.init
    have headerLen : (ten c b).length = 10 := rfl
    rw [app,app,app,linearWords _ _ (by rw [headerLen]; omega),
      linearBytes _ _ (by rw [UInt64.toNat_toBitVec]; omega),
      linearWords _ _ (by omega),linearWords _ _ (by rw [List.length_replicate]; omega),
      headerLen,UInt64.toNat_toBitVec,List.length_replicate]
    apply four <;> unfold ApartN at * <;> omega
  have h : (((P517.init c b).map Prod.fst).map (fun a => a.toNat)).Nodup := by
    rw [List.map_map]
    exact distinctNat
  have hm := List.pairwise_map.mp h
  refine List.Pairwise.imp ?_ hm
  intro a b hn eq
  subst b
  exact hn rfl

#print axioms linearBytes
#print axioms linearWords
#print axioms four
#print axioms distinct
end P518
