import Bound525
import Chain533

namespace Mir534
open P525 Sources531 Operational533 Observation532 Owner533 Chain533
set_option maxHeartbeats 6000000
set_option maxRecDepth 8192

-- Live scalar at entry is _4 for the two CAS sites and the guard value
-- for Drop. The word reference is the single futex modeled in Operational533.
structure Frame where
  pc : Nat
  tid : Nat
  live : Nat
  won : Bool
  timestamp : Nat

structure Transfer where
  op : Kind
  destination : Nat
  target : Nat
  deriving DecidableEq

def code : Nat → List Line
  | 100 => fastBlock100
  | 109 => fastBlock109
  | 118 => fastBlock118
  | 122 => fastBlock122
  | 200 => fastBlock200
  | 800 => fastBlock800
  | _ => []

-- Fail closed on register, order, receiver or continuation drift.
def evalBlock (a : Nat) (won : Bool) : List Line → Option Transfer
  | [.mWordRef 5 1,.mAcquire 6,.mLoad 4 5 6 1] => some ⟨.load,4,1⟩
  | [.mWordRef 48 1,.mAcquire 49,.mLoad 47 48 49 23] => some ⟨.load,47,23⟩
  | [.mWordRef 3 1,.mAcquire 4,.mLoad 2 3 4 1] => some ⟨.load,2,1⟩
  | [.mAddRunning 14 15,.mWordRef 17 1,.mCopyLocal 18 4,.mAcquire 19,
     .mAcquire 20,.mClaim 16 17 18 14 19 20 10] =>
    if a = 2 ∨ a = 3 ∨ a = 6 ∨ a = 7 then
      some ⟨.cas a (1 + (if a < 4 then 0 else 4)) won,16,10⟩ else none
  | [.mAddQueued 4 4,.mWordRef 37 1,.mCopyLocal 38 4,.mRelaxed 39,
     .mAcquire 40,.mEnqueue 36 37 7 38 39 40 19] =>
    if a = 1 then some ⟨.cas a (a+4) won,36,19⟩ else none
  | [.mGuardWord 8 1,.mGuardValue 5 1,.mRelease 6,.mSwap 4 8 5 6 1] =>
    if a = 0 ∨ a = 2 then some ⟨.swap a,4,1⟩ else none
  | _ => none

def decode (f : Frame) := evalBlock f.live f.won (code f.pc)

theorem sites (a : Nat) (b : Bool) :
    evalBlock a b fastBlock100 = some ⟨.load,4,1⟩ ∧
    evalBlock a b fastBlock122 = some ⟨.load,47,23⟩ ∧
    evalBlock a b fastBlock800 = some ⟨.load,2,1⟩ ∧
    evalBlock a b fastBlock109 = (if a = 2 ∨ a = 3 ∨ a = 6 ∨ a = 7 then
      some ⟨.cas a (1 + (if a < 4 then 0 else 4)) b,16,10⟩ else none) ∧
    evalBlock a b fastBlock118 = (if a = 1 then some ⟨.cas a (a+4) b,36,19⟩ else none) ∧
    evalBlock a b fastBlock200 = (if a = 0 ∨ a = 2 then some ⟨.swap a,4,1⟩ else none) :=
  ⟨rfl,rfl,rfl,rfl,rfl,rfl⟩

def response (v : Nat) : Kind → Prop
  | .load => True
  | .cas a _ b => b = true → v = a
  | .swap _ => v = 1 ∨ v = 5

theorem siteSafe {f : Frame} {x : Transfer} {v : Nat} (ok : decode f = some x)
    (resp : response v x.op) : allowed v x.op := by
  unfold decode code at ok
  have h := sites f.live f.won
  split at ok
  · rw [h.1] at ok; cases ok; trivial
  · rw [h.2.2.2.1] at ok
    split at ok
    · rename_i good
      cases ok
      exact ⟨resp,.inr ⟨good,by split <;> rfl⟩⟩
    · contradiction
  · rw [h.2.2.2.2.1] at ok
    split at ok
    · rename_i good
      cases ok
      exact ⟨resp,.inl ⟨.inl good,rfl⟩⟩
    · contradiction
  · rw [h.2.1] at ok; cases ok; trivial
  · rw [h.2.2.2.2.2] at ok
    split at ok
    · rename_i good
      cases ok
      exact ⟨resp,good⟩
    · contradiction
  · rw [h.2.2.1] at ok; cases ok; trivial
  · simp [evalBlock] at ok

abbrev Stream := Nat → Frame

def lower (q : Stream) : Schedule := fun i =>
  ⟨(q i).tid,((decode (q i)).getD ⟨.load,0,0⟩).op,(q i).timestamp⟩

-- The scheduler supplies read choices, weak-CAS outcomes, and owner discipline.
-- Every accepted occurrence must decode, including failed comparisons.
def Trace (q : Stream) (n : Nat) : Prop :=
  let p := lower q
  ∀ i < n, (∃ x, decode (q i) = some x ∧ response (observe p i).seen x.op) ∧
    view p i (p i).tid ≤ (p i).choice ∧ (p i).choice ≤ (history p i).length ∧
    (modifying p i = true → (p i).choice = (history p i).length) ∧ permits p i = true

private theorem accept (P : Prop) (d : Decidable P) (h : P) :
    @decide P d = true := @decide_eq_true P d h

theorem simulation {q : Stream} {n : Nat} (h : Trace q n) : legal (lower q) n = true := by
  apply Bool.and_eq_true_iff.mpr
  constructor
  · apply List.all_eq_true.mpr
    intro i hi
    obtain ⟨⟨x,eq,resp⟩,lo,up,rmw,_⟩ := h i (List.mem_range.mp hi)
    refine accept _ _ ?_
    have e : (lower q i).kind = x.op := by simp [lower,eq]
    exact ⟨lo,up,rmw,by rw [e]; exact siteSafe eq resp⟩
  · exact List.all_eq_true.mpr fun i hi => (h i (List.mem_range.mp hi)).2.2.2.2

theorem completedRead {q : Stream} {n i : Nat} (h : Trace q n) (lt : i < n)
    (pc : (q i).pc = 800) (zero : (observe (lower q) i).seen = 0) :
    ∃ c r, c < r ∧ r < i ∧ (q c).tid = (q r).tid ∧ src (lower q) i = some r ∧
      P521.sw (ev (lower q) n r) (ev (lower q) n i) := by
  have load : (lower q i).kind = .load := by simp [lower,decode,pc,code,fastBlock800,evalBlock]
  obtain ⟨c,r,hc,hr,_,tid,_,_,source,_,sync,_⟩ := completed (simulation h) lt load zero
  exact ⟨c,r,hc,hr,tid,source,sync⟩

theorem controls :
    evalBlock 3 false fastBlock109 = some ⟨.cas 3 1 false,16,10⟩ ∧
    evalBlock 7 true fastBlock109 = some ⟨.cas 7 5 true,16,10⟩ ∧
    evalBlock 1 true fastBlock118 = some ⟨.cas 1 5 true,36,19⟩ ∧
    evalBlock 0 true [.mWordRef 3 1,.mRelaxed 4,.mLoad 2 3 4 1] = none ∧
    evalBlock 0 true [.mWordRef 3 1,.mAcquire 4,.mLoad 2 3 4 2] = none ∧
    evalBlock 0 true [.mGuardWord 8 1,.mGuardValue 5 1,.mAcquire 6,.mSwap 4 8 5 6 1] = none := by
  decide +kernel

#print axioms sites
#print axioms siteSafe
#print axioms simulation
#print axioms completedRead
#print axioms controls
end Mir534
