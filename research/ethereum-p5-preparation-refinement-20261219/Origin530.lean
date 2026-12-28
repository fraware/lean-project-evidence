import Session530
namespace Origin530
open Session530 Translate529 Machine530 P521
set_option maxHeartbeats 4000000

theorem swapOnly {s : State} {t n : Nat} {p : Primitive}
    (h : decode s t p = some (n,.publish)) : p = .swap 0 := by
  cases p with
  | load id => cases eq : resolve s id <;> simp [decode,eq] at h
  | swap d =>
    simp only [decode] at h
    split at h
    · contradiction
    split at h
    · next eq => rw [eq]
    split at h <;> simp at h
  | cas expected desired won id =>
    cases eq : resolve s id with
    | none => simp [decode,eq] at h
    | some rank =>
      cases won <;> simp [decode,eq] at h <;> split at h <;> simp_all <;>
        split at h <;> simp_all

theorem tickSource {s z : State} {i t : Nat} {p : Primitive} {a : Action}
    (step : tick s i t p = some z) (ha : a ∈ z.rows) (pub : a.op = .publish) :
    a ∈ s.rows ∨ (a.stamp,a.thread,Primitive.swap 0) = (i,t,p) := by
  cases eq : decode s t p with
  | none => simp [tick,eq] at step
  | some pair =>
    obtain ⟨n,op⟩ := pair
    have reduce (f : Nat × Op → Option State) : (some (n,op) >>= f) = f (n,op) := rfl
    simp only [tick,eq,reduce] at step
    repeat first | contradiction | split at step
    all_goals try contradiction
    all_goals
      have ez := Option.some.inj step
      subst z
      change a ∈ (⟨i,t,n,op⟩ : Action) :: s.rows at ha
      rcases List.mem_cons.mp ha with same | old
      · subst a
        change op = .publish at pub
        subst op
        rw [swapOnly eq]
        exact .inr rfl
      · exact .inl old

def exec (s : State) (xs : List Input) :=
  xs.foldlM (fun q i => tick q i.1 i.2.1 i.2.2) s

theorem origin {xs : List Input} {s z : State} {a : Action}
    (h : exec s xs = some z) (ha : a ∈ z.rows) (pub : a.op = .publish) :
    a ∈ s.rows ∨ (a.stamp,a.thread,Primitive.swap 0) ∈ xs := by
  induction xs generalizing s with
  | nil =>
    have eq : s = z := Option.some.inj h
    exact .inl (eq.symm ▸ ha)
  | cons i xs ih =>
    cases e : tick s i.1 i.2.1 i.2.2 with
    | none => simp [exec,e] at h
    | some t =>
      have tail : exec t xs = some z := by simpa [exec,e] using h
      rcases ih tail with old | mem
      · rcases tickSource e old pub with prior | first
        · exact .inl prior
        · exact .inr (List.mem_cons.mpr (.inl first))
      · exact .inr (List.mem_cons_of_mem _ mem)

theorem payload {l : Ledger529.Ledger} {p n k : Nat} {r : Request} {s : State}
    (h : Session530.check l p n k r = some s)
    {w : Event} (mem : w ∈ graph s) (wr : w.writes = true) (done : w.dst = 0) :
    Command.finish w.tick w.tid (handle l p n k) ∈ r.beforeUse := by
  obtain ⟨_,path,matchHandle,_,_⟩ := Session530.sound h
  obtain ⟨a,ma,rfl⟩ := List.mem_map.mp mem
  have pub : a.op = .publish := by
    change writes a.op = true at wr
    change result (s.val a.rank) a.op = 0 at done
    cases eq : a.op <;> simp [eq,writes,result] at wr done ⊢
    split at done <;> contradiction
  have occurred := origin (s := Machine530.empty) (xs := history r) path ma pub
  have found : (a.stamp,a.thread,Primitive.swap 0) ∈ r.beforeUse.filterMap atom := by
    simpa [Machine530.empty,history] using occurred
  obtain ⟨c,hc,eq⟩ := List.mem_filterMap.mp found
  cases c with
  | ledger => contradiction
  | finish i t u =>
    obtain ⟨ei,et⟩ : i = a.stamp ∧ t = a.thread := by simpa [atom] using eq
    rw [matchHandle _ _ _ hc,ei,et] at hc
    exact hc
  | atomic i t op =>
    obtain ⟨_,_,eo⟩ : i = a.stamp ∧ t = a.thread ∧ op = .swap 0 := by simpa [atom] using eq
    subst op
    unfold Session530.check at h
    split at h
    · contradiction
    split at h
    next all =>
      have bad := List.all_eq_true.mp all _ hc
      contradiction
    · contradiction

#print axioms swapOnly
#print axioms tickSource
#print axioms origin
#print axioms payload
end Origin530
