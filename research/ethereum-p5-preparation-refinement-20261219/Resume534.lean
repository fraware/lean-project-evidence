import Dispatch534
namespace Resume534
open P525 Mir534 Dispatch534 Operational533 Observation532 Sources531
set_option maxHeartbeats 6000000

-- No assumption about the incoming word at a load. Recover its range from
-- the modifying occurrence selected by the operational history.
def reachable (v : Nat) := v = 0 ∨ v = 1 ∨ v = 2 ∨ v = 3 ∨ v = 5

theorem produces {f : Frame} {x : Transfer} (ok : decode f = some x) :
    reachable (output x.op) := by
  have h := sites f.live f.won
  unfold decode code at ok
  split at ok
  · rw [h.1] at ok; cases ok; exact .inl rfl
  · rw [h.2.2.2.1] at ok
    split at ok
    · cases ok
      simp only [output,reachable]
      split <;> decide
    · contradiction
  · rw [h.2.2.2.2.1] at ok
    split at ok
    · rename_i one
      cases ok
      simp [output,reachable,one]
    · contradiction
  · rw [h.2.1] at ok; cases ok; exact .inl rfl
  · rw [h.2.2.2.2.2] at ok
    split at ok
    · rename_i valid
      cases ok
      simp only [output,reachable]
      omega
    · contradiction
  · rw [h.2.2.1] at ok; cases ok; exact .inl rfl
  · simp [evalBlock] at ok

theorem readRange {q : Stream} {n i : Nat} (h : Trace q n) (lt : i < n) :
    reachable (observe (lower q) i).seen := by
  cases eq : src (lower q) i with
  | none => simp [observe,eq,reachable]
  | some w =>
    have mem : w ∈ history (lower q) i := by
      unfold src at eq
      split at eq
      · contradiction
      · exact List.mem_of_getElem? eq
    have prior := List.mem_range.mp (List.mem_filter.mp mem).1
    obtain ⟨x,hx,_⟩ := (h w (Nat.lt_trans prior lt)).1
    have op : (lower q w).kind = x.op := by simp [lower,hx]
    simpa only [observe,eq,Option.map_some,Option.getD_some,op] using produces hx

-- Decode the Err discriminant, payload copy and back edge of either CAS.
def retry (v : Nat) : List Line → List Line → Option (Nat × Nat)
  | [.mDisc 21 16,.mSwitch2 21 1 11 0 12 27],
    [.mFailed 22 16,.mCopyLocal 4 22,.mGotoBB pc] => some (pc,v)
  | [.mDisc 41 36,.mSwitch2 41 1 20 0 21 27],
    [.mFailed 42 36,.mCopyLocal 4 42,.mGotoBB pc] => some (pc,v)
  | _, _ => none

def resume (v : Nat) (x : Transfer) : Option Dispatch534.Exit := do
  let (pc,word) ← match x.op,x.destination,x.target with
    | .cas _ _ false,16,10 => retry v fastBlock110 fastBlock111
    | .cas _ _ false,36,19 => retry v fastBlock119 fastBlock120
    | _,_,_ => none
  execute word 5 pc 0

theorem next {q : Stream} {n i : Nat} (h : Trace q n) (lt : i < n)
    {x : Transfer} (ok : decode (q i) = some x) {a b : Nat}
    (fail : x.op = .cas a b false) :
    let v := (observe (lower q) i).seen
    resume v x = some (expected v) := by
  have range := readRange h lt
  unfold reachable at range
  have bound : (observe (lower q) i).seen < 8 := by omega
  have result := dispatch ⟨_,bound⟩
  have sitesOk := sites (q i).live (q i).won
  unfold decode code at ok
  split at ok
  · rw [sitesOk.1] at ok; cases ok; cases fail
  · rw [sitesOk.2.2.2.1] at ok
    split at ok
    · cases ok
      simp only [Kind.cas.injEq] at fail
      rw [show (q i).won = false from fail.2.2]
      exact result
    · contradiction
  · rw [sitesOk.2.2.2.2.1] at ok
    split at ok
    · cases ok
      simp only [Kind.cas.injEq] at fail
      rw [show (q i).won = false from fail.2.2]
      exact result
    · contradiction
  · rw [sitesOk.2.1] at ok; cases ok; cases fail
  · rw [sitesOk.2.2.2.2.2] at ok
    split at ok <;> cases ok <;> cases fail
  · rw [sitesOk.2.2.1] at ok; cases ok; cases fail
  · simp [evalBlock] at ok

#print axioms produces
#print axioms readRange
#print axioms next
end Resume534
