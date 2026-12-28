import Translate529

namespace Coherence532
open Translate529

-- One atomic object. Tags are per-occurrence identifiers, ordered within
-- each thread only. None names the initialization of the futex word.
structure Occ where
  tag : Nat
  tid : Nat
  source : Option Nat
  op : Op

structure Model where
  events : List Occ
  order : List Nat
  dest : Nat → Nat
  hb : Occ → Occ → Prop

def index (m : Model) : Option Nat → Nat
  | none => 0
  | some id => m.order.idxOf id + 1

def value (m : Model) : Nat → Nat
  | 0 => 3
  | n+1 => m.dest (m.order[n]?.getD 0)

def lower (m : Model) (x : Occ) : Action :=
  ⟨x.tag,x.tid,index m x.source,x.op⟩

-- The RMW reads the immediately preceding modification. rr and wr are
-- the read-read and write-read coherence consequences for this object.
-- Every event has a read half, including failed comparisons.
structure Permitted (m : Model) : Prop where
  ids : (m.events.map Occ.tag).Nodup
  mo : m.order.Nodup
  domain : ∀ id, id ∈ m.order ↔ ∃ x ∈ m.events, writes x.op = true ∧ x.tag = id
  rf : ∀ x ∈ m.events, ∀ id, x.source = some id → id ∈ m.order
  immediate : ∀ x ∈ m.events, writes x.op = true →
    m.order[index m x.source]? = some x.tag
  effect : ∀ x ∈ m.events, writes x.op = true →
    m.dest x.tag = result (value m (index m x.source)) x.op
  site : ∀ x ∈ m.events, guard (value m (index m x.source)) x.op
  program : ∀ x ∈ m.events, ∀ y ∈ m.events, x.tid = y.tid → x.tag < y.tag → m.hb x y
  rr : ∀ x y, m.hb x y → index m x.source ≤ index m y.source
  wr : ∀ x y, m.hb x y → writes x.op = true → index m (some x.tag) ≤ index m y.source

variable {m : Model}

private theorem locate (l : List Nat) (i id : Nat) (nd : l.Nodup)
    (e : l[i]? = some id) : l.idxOf id = i := by
  induction l generalizing i with
  | nil => simp at e
  | cons a l ih =>
    rw [List.nodup_cons] at nd
    cases i with
    | zero =>
      simp at e
      subst id
      simp
    | succ i =>
      simp only [List.getElem?_cons_succ] at e
      have ne : a ≠ id := by
        intro eq
        subst id
        exact nd.1 (List.mem_of_getElem? e)
      simp [List.idxOf_cons,ne,ih i nd.2 e]

theorem position (h : Permitted m) {x : Occ} (hx : x ∈ m.events)
    (w : writes x.op = true) : rankAfter (lower m x) = index m (some x.tag) := by
  have e := h.immediate x hx w
  have loc := locate _ _ _ h.mo e
  change rankAfter (lower m x) = m.order.idxOf x.tag + 1
  simp [rankAfter,lower,w,loc]

theorem distinct (h : Permitted m) :
    (((m.events.map (lower m)).filter (fun a => writes a.op)).map rankAfter).Nodup := by
  have aux : ∀ l : List Occ, (∀ a ∈ l, a ∈ m.events) → (l.map Occ.tag).Nodup →
      (((l.map (lower m)).filter (fun a => writes a.op)).map rankAfter).Nodup := by
    intro l
    induction l with
    | nil => simp
    | cons a l ih =>
      intro sub nd
      rw [List.map_cons,List.nodup_cons] at nd
      have tail := ih (fun b hb => sub b (by simp [hb])) nd.2
      rw [List.map_cons,List.filter_cons]
      have waeq : writes (lower m a).op = writes a.op := rfl
      rw [waeq]
      split
      · rename_i wa
        rw [List.map_cons,List.nodup_cons]
        refine ⟨?_,tail⟩
        intro bad
        obtain ⟨b,hb,e⟩ := List.mem_map.mp bad
        obtain ⟨bm,wb⟩ := List.mem_filter.mp hb
        obtain ⟨c,hc,rfl⟩ := List.mem_map.mp bm
        have ea := h.immediate a (sub a (by simp)) wa
        have ec := h.immediate c (sub c (by simp [hc])) wb
        change writes c.op = true at wb
        simp only [rankAfter,lower,wa,wb,↓reduceIte,Nat.add_right_cancel_iff] at e
        rw [e,ea] at ec
        exact nd.1 (List.mem_map.mpr ⟨c,hc,(Option.some.inj ec).symm⟩)
      · exact tail
  exact aux _ (fun _ hx => hx) h.ids

theorem ranked (h : Permitted m) : Ranked (m.events.map (lower m)) (value m) := by
  refine ⟨rfl,?_,distinct h,?_,?_,?_,?_⟩
  · simpa only [List.map_map,Function.comp_def,lower] using h.ids
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    cases e : x.source with
    | none => exact .inl (by simp [lower,e,index])
    | some id =>
      obtain ⟨y,hy,w,rfl⟩ := (h.domain id).mp (h.rf x hx id e)
      exact .inr ⟨lower m y,List.mem_map.mpr ⟨y,hy,rfl⟩,w,
        by rw [position h hy w]; simp [lower,e]⟩
  · intro a ha w
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    change writes x.op = true at w
    simp [rankAfter,lower,w,value,h.immediate x hx w,h.effect x hx w]
  · intro a ha
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    exact h.site x hx
  · intro a ha b hb same early
    obtain ⟨x,hx,rfl⟩ := List.mem_map.mp ha
    obtain ⟨y,hy,rfl⟩ := List.mem_map.mp hb
    have order := h.program x hx y hy same early
    cases w : writes x.op with
    | false => simpa [rankAfter,lower,w] using h.rr x y order
    | true => rw [position h hx w]; exact h.wr x y order w

theorem projection (h : Permitted m) :
    Visibility528.Execution ((m.events.map (lower m)).map (emit (value m))) :=
  translate (ranked h)

-- Recover reads-from as an equivalence on original occurrence IDs.
-- In particular, equality of observed numeric values is insufficient.
def event (m : Model) (x : Occ) := emit (value m) (lower m x)

theorem exactRF (h : Permitted m) {x y : Occ}
    (hx : x ∈ m.events) (hy : y ∈ m.events) :
    P521.rf (event m x) (event m y) ↔ writes x.op = true ∧ y.source = some x.tag := by
  constructor
  · rintro ⟨w,eq,_⟩
    change writes x.op = true at w
    change rankAfter (lower m x) = index m y.source at eq
    refine ⟨w,?_⟩
    cases e : y.source with
    | none =>
      rw [e] at eq
      simp [rankAfter,lower,w,index] at eq
    | some id =>
      obtain ⟨z,hz,wz,rfl⟩ := (h.domain id).mp (h.rf y hy id e)
      rw [e,← position h hz wz] at eq
      simp only [rankAfter,lower,w,wz,↓reduceIte,Nat.add_right_cancel_iff] at eq
      have ex := h.immediate x hx w
      rw [eq,h.immediate z hz wz] at ex
      exact ex
  · rintro ⟨w,e⟩
    have eq : rankAfter (lower m x) = (lower m y).rank := by
      rw [position h hx w]; simp [lower,e]
    exact ⟨w,eq,((ranked h).step (lower m x)
      (List.mem_map.mpr ⟨x,hx,rfl⟩) w).symm.trans (congrArg (value m) eq)⟩

#print axioms exactRF
#print axioms position
#print axioms distinct
#print axioms ranked
#print axioms projection
end Coherence532
