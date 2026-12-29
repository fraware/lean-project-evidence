import Engine535
namespace Continuation535
open Mir534 Engine535 Operational533

set_option maxHeartbeats 6000000

def conforms (f : Frame) : Phase → Prop
  | .check => f.pc = 800
  | .enter => f.pc = 100
  | .claim v => f.pc = 109 ∧ f.live = v
  | .enqueue => f.pc = 118 ∧ f.live = 1
  | .wake => f.pc = 122
  | .finish => f.pc = 200 ∧ (f.live = 0 ∨ f.live = 2)
  | .done => False

theorem emitted {q : Stream} {i : Nat} {c : Choice} {f : Frame}
    (made : emitFrame q i c = some f) :
    f.tid = c.tid ∧ conforms f (localAt q i f.tid) := by
  unfold emitFrame at made
  dsimp only at made
  split at made <;> cases made <;> simp_all [conforms] <;> split <;> simp

variable {c : Nat → Choice} {n i j : Nat}

theorem source (ok : check c n = true) (lt : j < n) :
    let q := generate c n
    (q j).tid = (c j).tid ∧ conforms (q j) (localAt q j (q j).tid) := by
  have good : accept (generate c n) j (c j) = true :=
    List.all_eq_true.mp ok j (List.mem_range.mpr lt)
  unfold accept at good
  exact emitted (of_decide_eq_true (Bool.and_eq_true_iff.mp
    (Bool.and_eq_true_iff.mp good).1).1)

def Follows (q : Stream) (a b : Nat) :=
  a < b ∧ (q a).tid = (q b).tid ∧ ∀ k, a < k → k < b → (q k).tid ≠ (q a).tid

theorem gap {q : Stream} (lt : i < j)
    (between : ∀ k, i < k → k < j → (q k).tid ≠ (q i).tid) :
    localAt q j (q i).tid = advanceThread (q i) (observe (lower q) i).seen := by
  have le : i+1 ≤ j := lt
  clear lt
  induction le with
  | refl => simp [localAt]
  | @step k le ih =>
    rw [localAt.eq_2,ite_eq_right (between k le (Nat.lt_succ_self _))]
    exact ih fun r a b => between r a (by omega)

theorem threadStep (ok : check c n = true) (lt : j < n)
    (next : Follows (generate c n) i j) :
    let q := generate c n
    conforms (q j) (advanceThread (q i) (observe (lower q) i).seen) := by
  have h := (source ok lt).2
  rw [← next.2.1, gap next.1 next.2.2] at h
  exact h

theorem failed (ok : check c n = true) (lt : j < n)
    (next : Follows (generate c n) i j)
    (site : (generate c n i).pc = 109 ∨ (generate c n i).pc = 118)
    (lost : (generate c n i).won = false) :
    let q := generate c n
    let v := (observe (lower q) i).seen
    ((v = 2 ∨ v = 3) ∧ (q j).pc = 109 ∧ (q j).live = v) ∨
    (v = 1 ∧ (q j).pc = 118 ∧ (q j).live = 1) ∨
    (v = 5 ∧ (q j).pc = 122) := by
  let q := generate c n
  let v := (observe (lower q) i).seen
  have step : conforms (q j) (branch v) := by
    have h := threadStep ok lt next
    rcases site with s | s <;> simpa [advanceThread,s,lost,q,v] using h
  have reach : Resume534.reachable v := Resume534.readRange (simulate ok) (Nat.lt_trans next.1 lt)
  have bound : v < 8 := by unfold Resume534.reachable at reach; omega
  have disp : Dispatch534.execute v 5 1 0 = some (Dispatch534.expected v) :=
    Dispatch534.dispatch ⟨v,bound⟩
  unfold branch at step
  rw [disp] at step
  change ((v = 2 ∨ v = 3) ∧ (q j).pc = 109 ∧ (q j).live = v) ∨
    (v = 1 ∧ (q j).pc = 118 ∧ (q j).live = 1) ∨ (v = 5 ∧ (q j).pc = 122)
  rcases reach with e | e | e | e | e <;> simp [e,Dispatch534.expected,conforms] at step ⊢ <;> exact step

theorem release (ok : check c n = true) (lt : j < n)
    (next : Follows (generate c n) i j)
    (site : (generate c n i).pc = 109) (won : (generate c n i).won = true) :
    (generate c n j).pc = 200 ∧ ((generate c n j).live = 0 ∨ (generate c n j).live = 2) := by
  simpa [advanceThread,site,won,conforms] using threadStep ok lt next

theorem observed (ok : check c n = true) (lt : j < n)
    (pc : (generate c n j).pc = 800)
    (zero : (observe (lower (generate c n)) j).seen = 0) :
    let q := generate c n
    ∃ a r, a < r ∧ r < j ∧ (c a).tid = (c r).tid ∧
      src (lower q) j = some r ∧
      P521.sw (Chain533.ev (lower q) n r) (Chain533.ev (lower q) n j) := by
  obtain ⟨a,r,ar,rj,same,rf,sw⟩ := completedRead (simulate ok) lt pc zero
  have earlier := Nat.lt_trans rj lt
  rw [(source ok (Nat.lt_trans ar earlier)).1,(source ok earlier).1] at same
  exact ⟨a,r,ar,rj,same,rf,sw⟩

#print axioms observed
#print axioms emitted
#print axioms source
#print axioms gap
#print axioms threadStep
#print axioms failed
#print axioms release
end Continuation535
