import Bridge514
namespace P515
open P52 (Entry)
abbrev Key := UInt64
abbrev Rows := List Entry

-- A page has a child before each separator and one final edge.
-- Leaf edges point to tip. The sibling spine is separate from child descent.
inductive Tree where
  | tip
  | edge (child : Tree)
  | slot (child : Tree) (e : Entry) (tail : Tree)
open P515.Tree

def flat : Tree → Rows
  | tip => []
  | edge c => flat c
  | slot c e t => flat c ++ e :: flat t

def width : Tree → Nat
  | slot _ _ t => 1 + width t
  | _ => 0

inductive Change where
  | stay (node : Tree) (atIndex : Nat)
  | up (left : Tree) (pivot : Entry) (right : Tree)
open Change

def rootOf : Change → Tree
  | stay n _ => n
  | up l e r => slot l e (edge r)

def cut : Nat → Tree → Change
  | 0, slot c e t => up (edge c) e t
  | i+1, slot c e t =>
    match cut i t with
    | up l k r => up (slot c e l) k r
    | stay _ _ => stay (slot c e t) 0
  | _, t => stay t 0

theorem cut_flat (i : Nat) (t : Tree) : flat (rootOf (cut i t)) = flat t := by
  induction i generalizing t with
  | zero => cases t <;> rfl
  | succ i ih =>
    cases t with
    | tip | edge => rfl
    | slot c e t =>
      have h := ih t
      cases he : cut i t with
      | stay => simp [cut, he, rootOf]
      | up l k r =>
        rw [he] at h
        change flat l ++ k :: flat r = flat t at h
        simp [cut, he, rootOf, flat, h]

-- Positions refer to the page AFTER adding the incoming separator.
def pivot (i : Nat) := if i < 5 then 5 else if i = 5 then 6 else if i = 6 then 5 else 6

def balance : Change → Change
  | stay page i => if width page > 11 then cut (pivot i) page else stay page i
  | up l e r => up l e r

theorem balance_flat (x : Change) : flat (rootOf (balance x)) = flat (rootOf x) := by
  cases x with
  | up => rfl
  | stay n i =>
    rw [balance]
    split
    · exact cut_flat _ _
    · rfl

def splice (x : Change) (rest : Tree → Tree) : Change :=
  match balance x with
  | stay c _ => stay (rest c) 0
  | up l k r => stay (slot l k (rest r)) 0

theorem splice_flat (x : Change) (rest : Tree → Tree) (tail : Rows)
    (h : ∀ c, flat (rest c) = flat c ++ tail) :
    flat (rootOf (splice x rest)) = flat (rootOf x) ++ tail := by
  rw [← balance_flat x]
  unfold splice
  cases balance x <;> simp [rootOf, flat, h]

def indexOf : Change → Nat
  | stay _ i => i
  | up _ _ _ => 0

def descend (k p : Key) : Tree → Change
  | tip => up tip (k,[p]) tip
  | edge c => splice (descend k p c) edge
  | slot c e t =>
    if k < e.1 then splice (descend k p c) (fun d => slot d e t)
    else if k = e.1 then stay (slot c (k,e.2 ++ [p]) t) 0
    else
      let x := descend k p t
      stay (slot c e (rootOf x)) (indexOf x + 1)

def insert (k p : Key) (t : Tree) := rootOf (balance (descend k p t))

def put (k p : Key) : Rows → Rows
  | [] => [(k,[p])]
  | e :: t =>
    if k < e.1 then (k,[p]) :: e :: t
    else if k = e.1 then (k,e.2 ++ [p]) :: t
    else e :: put k p t

def Sorted (xs : Rows) := xs.Pairwise (fun a b => a.1 < b.1)

theorem left_of (k p : Key) (l : Rows) (e : Entry) (r : Rows) (lt : k < e.1) :
    put k p (l ++ e :: r) = put k p l ++ e :: r := by
  induction l with
  | nil => simp [put, lt]
  | cons a l ih =>
    simp only [List.cons_append, put]
    by_cases h : k < a.1
    · rw [ite_eq_left h, ite_eq_left h]; rfl
    · rw [ite_eq_right h, ite_eq_right h]
      by_cases eq : k = a.1
      · rw [ite_eq_left eq, ite_eq_left eq]; rfl
      · rw [ite_eq_right eq, ite_eq_right eq, ih]; rfl

theorem past_keys (k p : Key) (l r : Rows) (h : ∀ a ∈ l, a.1 < k) :
    put k p (l ++ r) = l ++ put k p r := by
  induction l with
  | nil => rfl
  | cons a l ih =>
    have lt := h a List.mem_cons_self
    have hh : ∀ b ∈ l, b.1 < k := fun b hb => h b (List.mem_cons_of_mem _ hb)
    have hn : ¬ k < a.1 := UInt64.lt_asymm lt
    have he : k ≠ a.1 := Ne.symm (UInt64.ne_of_lt lt)
    simp [put, hn, he, ih hh]

theorem descend_flat (k p : Key) (t : Tree) (h : Sorted (flat t)) :
    flat (rootOf (descend k p t)) = put k p (flat t) := by
  induction t with
  | tip => rfl
  | edge c ih =>
    rw [descend, splice_flat _ edge [] (by intro d; simp [flat]), List.append_nil]
    exact ih h
  | slot c e t ic it =>
    change Sorted (flat c ++ e :: flat t) at h
    obtain ⟨hl,hr,cross⟩ := List.pairwise_append.mp h
    have ht := (List.pairwise_cons.mp hr).2
    rw [descend, flat]
    split
    next lt =>
      rw [splice_flat _ _ (e :: flat t) (fun _ => rfl), ic hl, left_of k p _ e _ lt]
    next ge =>
      have pre : ∀ a ∈ flat c, a.1 < k := by
        intro a ha
        have := cross a ha e List.mem_cons_self
        exact UInt64.lt_iff_toNat_lt.mpr
          (Nat.lt_of_lt_of_le (UInt64.lt_iff_toNat_lt.mp this)
            (Nat.le_of_not_gt (fun h => ge (UInt64.lt_iff_toNat_lt.mpr h))))
      rw [past_keys _ _ _ _ pre, put, ite_eq_right ge]
      by_cases eq : k = e.1
      · rw [ite_eq_left eq, ite_eq_left eq]
        rfl
      · rw [ite_eq_right eq, ite_eq_right eq]
        change flat c ++ e :: flat (rootOf (descend k p t)) = _
        rw [it ht]

theorem insert_flat (k p : Key) (t : Tree) (h : Sorted (flat t)) :
    flat (insert k p t) = put k p (flat t) :=
  (balance_flat _).trans (descend_flat k p t h)

open P514 (lookup)
theorem absent (k : Key) (xs : Rows) (h : ∀ a ∈ xs, k < a.1) :
    lookup k xs = none := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    rcases a with ⟨j,v⟩
    have lt : k < j := h _ List.mem_cons_self
    have ne : k ≠ j := UInt64.ne_of_lt lt
    simpa [lookup, ne] using ih (fun b hb => h b (List.mem_cons_of_mem _ hb))

theorem above (a k p : Key) (xs : Rows) (lt : a < k)
    (h : ∀ b ∈ xs, a < b.1) : ∀ b ∈ put k p xs, a < b.1 := by
  induction xs with
  | nil => simpa [put] using lt
  | cons e xs ih =>
    have tail : ∀ b ∈ xs, a < b.1 := fun b hb => h b (List.mem_cons_of_mem _ hb)
    have hd := h e List.mem_cons_self
    rw [put]
    split
    · exact List.forall_mem_cons.mpr ⟨lt,h⟩
    · split
      · exact List.forall_mem_cons.mpr ⟨lt,tail⟩
      · exact List.forall_mem_cons.mpr ⟨hd,ih tail⟩

theorem put_sorted (k p : Key) (xs : Rows) (h : Sorted xs) : Sorted (put k p xs) := by
  induction xs with
  | nil => simp [Sorted,put]
  | cons e xs ih =>
    obtain ⟨le, tail⟩ := List.pairwise_cons.mp h
    rw [put]
    split
    next lt =>
      refine List.pairwise_cons.mpr ⟨?_,h⟩
      intro b hb
      change k < b.1
      rcases List.mem_cons.mp hb with rfl | hb
      · exact lt
      · have := le b hb
        exact UInt64.lt_trans lt this
    next ge =>
      split
      next eq =>
        refine List.pairwise_cons.mpr ⟨?_,tail⟩
        intro b hb
        change k < b.1
        rw [eq]
        exact le b hb
      next ne =>
        have gt : e.1 < k := by
          apply UInt64.lt_iff_toNat_lt.mpr
          have a : ¬ k.toNat < e.1.toNat := fun h => ge (UInt64.lt_iff_toNat_lt.mpr h)
          have b : k.toNat ≠ e.1.toNat := fun h => ne (UInt64.toNat_inj.mp h)
          omega
        exact List.pairwise_cons.mpr ⟨above _ _ _ _ gt le,ih tail⟩

theorem hit (k p : Key) (xs : Rows) (h : Sorted xs) :
    lookup k (put k p xs) = some ((lookup k xs).getD [] ++ [p]) := by
  induction xs with
  | nil => simp [put,lookup]
  | cons e xs ih =>
    rcases e with ⟨a,v⟩
    obtain ⟨le,tail⟩ := List.pairwise_cons.mp h
    by_cases lt : k < a
    · have ne : k ≠ a := UInt64.ne_of_lt lt
      have ha := absent k xs (by
        intro b hb
        have hh : a < b.1 := le b hb
        exact UInt64.lt_trans lt hh)
      simp [lookup,put,lt,ne,ha]
    · by_cases eq : k = a
      · subst a
        simp [lookup, put]
      · simp [lookup, put, lt, eq, ih tail]

theorem miss (k p j : Key) (xs : Rows) (ne : j ≠ k) :
    lookup j (put k p xs) = lookup j xs := by
  induction xs with
  | nil => simp [put,lookup,ne]
  | cons e xs ih =>
    rcases e with ⟨a,v⟩
    by_cases lt : k < a
    · simp [put,lookup,lt,ne]
    · by_cases he : k = a
      · subst a
        simp [put,lookup,ne]
      · simp [put,lookup,lt,he,ih]

theorem member (j : Key) (v : List Key) (xs : Rows) (h : Sorted xs) :
    (j,v) ∈ xs ↔ lookup j xs = some v := by
  induction xs with
  | nil => simp [lookup]
  | cons e xs ih =>
    rcases e with ⟨a,u⟩
    obtain ⟨le,tail⟩ := List.pairwise_cons.mp h
    by_cases eq : j = a
    · subst j
      have ha : (a,v) ∉ xs := by
        intro hv
        have hn : a < a := le (a,v) hv
        exact UInt64.lt_irrefl _ hn
      simp [lookup, ha, eq_comm]
    · simp [lookup, eq, ih tail]

theorem tree_sorted (m : P51.Groups) : Sorted m.toList := by
  apply Std.TreeMap.ordered_keys_toList.imp
  intro a b h
  exact (compareOfLessAndEq_eq_lt (x := a.1) (y := b.1)).mp h

theorem tree_lookup (m : P51.Groups) (j : Key) : lookup j m.toList = m[j]? := by
  have he : ∀ v, lookup j m.toList = some v ↔ m[j]? = some v :=
    fun v => (member j v _ (tree_sorted m)).symm.trans Std.TreeMap.mem_toList_iff_getElem?_eq_some
  cases hx : lookup j m.toList with
  | some v => exact ((he v).mp hx).symm
  | none =>
    cases hy : m[j]? with
    | none => rfl
    | some v => exact hx.symm.trans ((he v).mpr hy)

theorem no_dups {xs : Rows} (h : Sorted xs) : xs.Nodup := by
  refine List.Pairwise.imp ?_ h
  intro a b lt eq
  subst b
  exact UInt64.lt_irrefl _ lt

theorem step (t : Tree) (m : P51.Groups) (h : flat t = m.toList) (k p : Key) :
    flat (insert k p t) = (m.insert k (m.getD k [] ++ [p])).toList := by
  have ht := tree_sorted m
  rw [insert_flat _ _ _ (h.symm ▸ ht), h]
  have hs := put_sorted k p _ ht
  refine List.Perm.eq_of_pairwise ?_ hs (tree_sorted _) ?_
  · intro a _ b _ hab hba
    exact False.elim (UInt64.lt_asymm hab hba)
  · apply (List.perm_ext_iff_of_nodup (no_dups hs) (no_dups (tree_sorted _))).mpr
    rintro ⟨j,v⟩
    rw [member j v _ hs, Std.TreeMap.mem_toList_iff_getElem?_eq_some]
    by_cases eq : j = k
    · subst j
      rw [hit k p _ ht, tree_lookup, Std.TreeMap.getD_eq_getD_getElem?,
        Std.TreeMap.getElem?_insert_self]
    · rw [miss _ _ _ _ eq, tree_lookup]
      simp [Std.TreeMap.getElem?_insert, Ne.symm eq]

def addRow (t : Tree) (r : P51.Row) :=
  if r.1 = 0 then t else insert r.1 r.2.toUInt64 t

theorem fold (rows : List P51.Row) (t : Tree) (m : P51.Groups) (h : flat t = m.toList) :
    flat (rows.foldl addRow t) = (rows.foldl P51.push m).toList := by
  induction rows generalizing t m with
  | nil => exact h
  | cons r rs ih =>
    rw [List.foldl_cons, List.foldl_cons]
    apply ih
    unfold addRow P51.push
    split
    · exact h
    · exact step t m h _ _

theorem universal (xs : List UInt64) :
    flat (xs.zipIdx.foldl addRow tip) = P51.entries xs :=
  (fold xs.zipIdx tip ∅ (by rfl)).trans (P51.grouping xs)

#print axioms cut_flat
#print axioms balance_flat
#print axioms splice_flat
#print axioms left_of
#print axioms past_keys
#print axioms descend_flat
#print axioms insert_flat
#print axioms absent
#print axioms above
#print axioms put_sorted
#print axioms hit
#print axioms miss
#print axioms member
#print axioms tree_sorted
#print axioms tree_lookup
#print axioms no_dups
#print axioms step
#print axioms fold
#print axioms universal
end P515
