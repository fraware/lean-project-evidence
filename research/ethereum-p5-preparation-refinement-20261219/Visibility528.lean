import Graph521
namespace Visibility528
open P521

-- One atomic word. All modifications after initialization are RMWs.
-- Slot operations are non-atomic and have their own local timestamps.
structure Execution (g : List Event) : Prop where
  coherent : Four g
  ids : (g.map Event.tick).Nodup
  moIds : ((g.filter Event.writes).map finish).Nodup
  reads : ∀ y ∈ g, (y.src = 0 ∧ y.seen = 3) ∨ ∃ w ∈ g, rf w y
  allowed : ∀ w ∈ g, w.writes = true → w.seen ≠ 0
  rel : ∀ w ∈ g, w.writes = true → w.dst = 0 → w.release = true
  acq : ∀ y ∈ g, y.seen = 0 → y.acquire = true

variable {g : List Event}

theorem projection (e : Execution g) :
    valid g = true ∧ noReset g = true ∧ protocol g = true := by
  refine ⟨Bool.and_eq_true_iff.mpr ⟨Bool.and_eq_true_iff.mpr
    ⟨Bool.and_eq_true_iff.mpr ⟨exactCheck.mpr e.coherent,decide_eq_true e.ids⟩,
      decide_eq_true e.moIds⟩,?_⟩,?_,?_⟩
  · apply List.all_eq_true.mpr
    intro y hy
    rcases e.reads y hy with ⟨z,s⟩ | ⟨w,hw,wr,eq,seen⟩
    · simp [source,z,s]
    have nz : y.src ≠ 0 := by
      rw [← eq,finish,ite_eq_left wr]
      omega
    rw [source,ite_eq_right (show ¬ (y.src == 0) = true from by simp [nz])]
    exact List.any_eq_true.mpr ⟨w,hw,by simp [wr,eq,seen]⟩
  · apply List.all_eq_true.mpr
    intro w hw
    cases h : w.writes with
    | false => simp
    | true => simp [e.allowed w hw h]
  · apply List.all_eq_true.mpr
    intro w hw
    by_cases hz : w.seen = 0
    · have h : w.writes = false := by
        cases eq : w.writes with
        | false => rfl
        | true => exact False.elim (e.allowed w hw eq hz)
      simp [h,hz,e.acq w hw hz]
    by_cases hd : w.dst = 0
    · cases h : w.writes with
      | false => simp [hz]
      | true => simp [hz,hd,e.rel w hw h hd]
    simp [hz,hd]

structure Access where
  tid : Nat
  tick : Nat
  slot : Nat

def Before (s : Access) (w : Event) := s.tid = w.tid ∧ s.tick < w.tick
def After (r : Event) (a : Access) := r.tid = a.tid ∧ r.tick < a.tick

-- This path contains only program order and synchronization on the Once word.
def PayloadHB (g : List Event) (s a : Access) :=
  ∃ w ∈ g, ∃ r ∈ g, Before s w ∧ HB g w r ∧ After r a

theorem visibility {slot : Nat} (e : Execution g) {x y : Event}
    (hx : x ∈ g) (hy : y ∈ g) (dx : x.seen = 0) (dy : y.seen = 0)
    (writes : ∀ w ∈ g, w.writes = true → w.dst = 0 →
      ∃ s : Access, Before s w ∧ s.slot = slot)
    {a b : Access} (ax : After x a) (by' : After y b)
    (sa : a.slot = slot) (sb : b.slot = slot) :
    ∃ w ∈ g, rf w x ∧ rf w y ∧
      (∀ z ∈ g, rf z x → z = w) ∧
      ∃ s : Access, s.slot = a.slot ∧ s.slot = b.slot ∧
        PayloadHB g s a ∧ PayloadHB g s b := by
  obtain ⟨v,n,p⟩ := projection e
  obtain ⟨_,w,hw,rx,ry,bx,byy⟩ := samePublication v n p hx hy dx dy
  obtain ⟨s,hs,eq⟩ := writes w hw rx.1 (rx.2.2.trans dx)
  exact ⟨w,hw,rx,ry,fun _ hz rz => uniqueRF v hz hw rz rx,s,eq.trans sa.symm,
    eq.trans sb.symm,⟨w,hw,x,hx,hs,bx,ax⟩,⟨w,hw,y,hy,hs,byy,by'⟩⟩

-- A reader samples the initial state after the release in occurrence numbering.
-- Its subsequent acquire reads the final release.
open P521.Controls
def old : Event := ⟨7,6,0,false,true,false,3,0⟩
def later : Event := ⟨8,6,5,false,true,false,0,0⟩
def stale := later :: old :: path
theorem separation : valid stale = true ∧ protocol stale = true ∧
    noReset stale = true ∧ locked stale = false ∧ rf done later := by
  refine ⟨by decide,by decide,by decide,by decide,rfl, rfl,rfl⟩

#print axioms projection
#print axioms visibility
#print axioms separation
end Visibility528
