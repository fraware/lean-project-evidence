import Bound525
import Slot526

namespace P526
open P525
set_option maxRecDepth 32768
set_option maxHeartbeats 32000000

-- The lock is symbolic. The result belongs to the initialize frame.
-- No equality of numerical frame IDs and physical addresses is assumed.
def root : Key := ⟨0,0⟩
def resultPlace := Place.localAt 300 3

inductive Outcome where
  | ok | err | panic
  deriving DecidableEq

inductive Value where
  | shared (p : Place)
  | unique (p : Place)
  | raw (p : Place)
  | callback
  | closure (slotPath selfPath resultPath : Place) (pending : Bool)
  | wrapped (inner : Value)
  | empty
  | adapter (p : Place)
  | success | failure | payload | errorValue
  | answer (o : Outcome)
  deriving DecidableEq

abbrev Bank := Place → Option Value
def put (h : Bank) (p : Place) (x : Option Value) : Bank :=
  fun q => if q = p then x else h q

def move (h : Bank) (a b : Place) : Option Bank := do
  let v ← h a
  if (h b).isSome then none else some (put (put h a none) b (some v))

theorem moved {h h' : Bank} {a b : Place} (ok : move h a b = some h') :
    h' a = none ∧ h' b = h a ∧ (∀ p, p ≠ a → p ≠ b → h' p = h p) := by
  cases e : h a with
  | none => simp [move,e] at ok
  | some v =>
    cases f : h b with
    | some w => simp [move,e,f] at ok
    | none =>
      have ne : a ≠ b := by intro eq; subst b; rw [e] at f; contradiction
      simp [move,e,f] at ok
      subst h'
      refine ⟨by simp [put,ne],by simp [put],?_⟩
      intro p pa pb
      simp [put,pa,pb]

structure FrameState where
  h : Bank
  target : Option Place := none
  dropped : Option Place := none
  stored : Option Place := none

def start : FrameState :=
  {h := put (put (fun _ => none) (.localAt 0 1) (some (.shared (.object root))))
    (.localAt 0 2) (some .callback)}

-- Only instructions of the selected place slice have a rule.
def step (o : Outcome) (b : Nat) (s : FrameState) (l : Line) : Option FrameState := do
  let atL := Place.localAt b
  let h := s.h
  let read := fun n => h (atL n)
  let set := fun n v => {s with h := put h (atL n) (some v)}
  match l with
  | .mMoveLocal a v => return {s with h := (← move h (atL v) (atL a))}
  | .mInitialize _ obj f _ _ | .mForce _ obj f _ _ =>
    let .shared p ← read obj | none
    let dest := if b == 0 then 300 else 400
    let h' ← move h (atL f) (.localAt dest 2)
    return {s with h := put h' (.localAt dest 1) (some (.shared p))}
  | .mOkUnit a => return set a .success
  | .mSlot a obj =>
    let .shared p ← read obj | none
    return set a (.shared (.field p 1))
  | .mOnce a obj | .mInnerOnce a obj =>
    let .shared p ← read obj | none
    return set a (.shared (.field p 0))
  | .mBorrowMut a v =>
    let _ ← read v
    return set a (.unique (atL v))
  | .mCapture a f v obj r =>
    let .callback ← read f | none
    let .shared p ← read v | none
    let .shared q ← read obj | none
    let .unique t ← read r | none
    return {s with h := put (put (put h (atL f) none) (atL r) none) (atL a) (some (.closure p q t true))}
  | .mSomeF a x =>
    let v ← read x
    return {s with h := put (put h (atL x) none) (atL a) (some (.wrapped v))}
  | .mAdapter a x =>
    let .unique p ← read x | none
    return {s with h := put (put h (atL x) none) (atL a) (some (.adapter p))}
  | .mCast a x =>
    let .unique p ← read x | none
    return set a (.unique p)
  | .mCall _ _ v _ _ =>
    return {s with h := (← move h (atL v) (.localAt 100 3))}
  | .mDynCall _ f _ _ _ =>
    let .unique p ← read f | none
    return {s with h := put h (.localAt 900 1) (some (.unique p))}
  | .mOptionRef a obj =>
    let .unique p ← read obj | none
    let .adapter q ← h p | none
    return set a (.unique q)
  | .mTake a v _ =>
    let .unique p ← read v | none
    let v ← h p
    match v with
    | .wrapped _ | .empty =>
      return {s with h := put (put h p (some .empty)) (atL a) (some v)}
    | _ => none
  | .mUnwrap a x _ =>
    let .wrapped c ← read x | none
    return {s with h := put (put h (atL x) none) (atL a) (some c)}
  | .mApplyInit _ f _ _ =>
    return {s with h := (← move h (atL f) (.localAt 700 1))}
  | .mUserFn a f =>
    let .closure p q t true ← read f | none
    return {s with h := put (put h (atL f) (some (.closure p q t false))) (atL a) (some .callback)}
  | .mUser a f _ =>
    let .callback ← read f | none
    let next := put h (atL f) none
    return {s with h := if o == .panic then next else put next (atL a) (some (.answer o))}
  | .mPayload a x =>
    let .answer .ok ← read x | none
    return {s with h := put (put h (atL x) none) (atL a) (some .payload)}
  | .mErrPayload a x =>
    let .answer .err ← read x | none
    return {s with h := put (put h (atL x) none) (atL a) (some .errorValue)}
  | .mSlotRef a obj =>
    let .closure p _ _ false ← read obj | none
    return set a (.shared p)
  | .mRawSlot a x _ _ =>
    let .shared p ← read x | none
    return set a (.raw p)
  | .mSlotMut a x =>
    let .raw p ← read x | none
    return set a (.unique p)
  | .mWrite _ ptr x _ _ =>
    let .unique p ← read ptr | none
    let .payload ← read x | none
    let next ← move h (atL x) p
    if s.target.isSome then none else return {s with h := next, target := some p}
  | .mErr a x =>
    let .errorValue ← read x | none
    return set a .failure
  | .mResultRef a obj =>
    let .closure _ _ p false ← read obj | none
    return set a (.unique p)
  | .mDropOld x _ _ =>
    let .unique p ← read x | none
    let .success ← h p | none
    return {s with h := put h p none, dropped := some p}
  | .mStoreResult ptr x =>
    let .unique p ← read ptr | none
    let .failure ← read x | none
    if s.dropped != some p then none else
      return {s with h := (← move h (atL x) p), stored := some p}
  -- P5.25 supplies control and the successful debug reference checks.
  | .mLitFalse _ | .mLitTrue _ | .mState _ _ _ | .mInner _ _ | .mBorrow _ _
  | .mTuple _ _ | .mPoison _ _ _ | .mPtrCast _ _ | .mAddr _ _ | .mAlign _
  | .mMaskPtr _ _ _ | .mAligned _ _ | .mAssertAlign _ _ _ | .mBoth _ _
  | .mNegate _ _ | .mAssertNonNull _ _ => return s
  | _ => none

def block (o : Outcome) (b : Nat) (ls : List Line) (s : FrameState) :=
  ls.foldlM (step o b) s

def capture (d : Bool) : Option FrameState := do
  let s ← block .ok 0 (if d then debugBlock3 else fastBlock3) start
  let s ← block .ok 300 (if d then debugBlock300 else fastBlock300) s
  block .ok 400 (if d then debugBlock403 else fastBlock403) s

def takeClosure (d : Bool) : Option FrameState := do
  let s ← capture d
  let s ← block .ok 100 (if d then debugBlock114 else fastBlock113) s
  let s ← block .ok 900 (if d then debugBlock900 else fastBlock900) s
  let s ← block .ok 900 (if d then debugBlock901 else fastBlock901) s
  block .ok 900 (if d then debugBlock902 else fastBlock902) s

def runSlice (d : Bool) (o : Outcome) : Option FrameState := do
  let s ← takeClosure d
  let s ← block o 700 (if d then debugBlock700 else fastBlock700) s
  match o with
  | .ok =>
    let s ← block o 700 (if d then debugBlock704 else fastBlock704) s
    if d then
      let s ← block o 700 debugBlock705 s
      let s ← block o 700 debugBlock715 s
      block o 700 debugBlock716 s
    else block o 700 fastBlock705 s
  | .err =>
    let s ← block o 700 (if d then debugBlock703 else fastBlock703) s
    block o 700 (if d then debugBlock709 else fastBlock709) s
  | .panic => return s

def captured := Value.closure (slot root) (.object root) resultPlace true

theorem paths (d : Bool) :
    (capture d).map (fun s => s.h (.localAt 400 5)) = some (some (.wrapped captured)) ∧
    (takeClosure d).map (fun s => (s.h (.localAt 700 1),s.h (.localAt 400 5),
      s.h (.localAt 900 3))) = some (some captured,some .empty,none) := by
  cases d <;> decide +kernel

def summary (s : FrameState) :=
  (s.target,s.dropped,s.stored,s.h (slot root),s.h resultPlace,
   s.h (.localAt 700 10),s.h (.localAt 700 4))

theorem success (d : Bool) :
    (runSlice d .ok).map summary =
      some (some (slot root),none,none,some .payload,some .success,none,none) := by
  cases d <;> rfl

theorem failure (d : Bool) :
    (runSlice d .err).map summary =
      some (none,some resultPlace,some resultPlace,none,some .failure,none,none) ∧
    (runSlice d .panic).map summary =
      some (none,none,none,none,some .success,none,none) := by
  cases d <;> exact ⟨rfl,rfl⟩

def instantiate (k : Key) : Place → Place
  | .object a => if a = root then .object k else .object a
  | .localAt f n => .localAt f n
  | .field p i => .field (instantiate k p) i

def fromSlice {α : Type} (d : Bool) (o : Outcome) (k : Key) (x : α) := do
  let info ← (runSlice d o).map summary
  let p ← info.1
  publish k (instantiate k p) x

theorem delivered {α : Type} (d : Bool) (k : Key) (x : α) :
    fromSlice d .ok k x = some (heldSlot k x,x) := by
  unfold fromSlice
  rw [success]
  have e : instantiate k (slot root) = slot k := by simp [slot,instantiate]
  exact (exactMove k _ x _ _).mpr ⟨e,rfl,rfl⟩

theorem absent {α : Type} (d : Bool) (k : Key) (x : α) :
    fromSlice d .err k x = none ∧ fromSlice d .panic k x = none := by
  unfold fromSlice
  rw [(failure d).1,(failure d).2]
  exact ⟨rfl,rfl⟩


-- An empty Option is a valid result of take. Its unwrap cannot succeed.
def second (d : Bool) : Option FrameState := do
  let s ← takeClosure d
  let s ← block .ok 900 (if d then debugBlock900 else fastBlock900) s
  block .ok 900 (if d then debugBlock901 else fastBlock901) s

def badTarget (d : Bool) : Option FrameState := do
  let s ← takeClosure d
  let swapped := Value.closure resultPlace (.object root) (slot root) true
  let s := {s with h := put s.h (.localAt 700 1) (some swapped)}
  let s ← block .ok 700 (if d then debugBlock700 else fastBlock700) s
  let s ← block .ok 700 (if d then debugBlock704 else fastBlock704) s
  block .ok 700 (if d then debugBlock716 else fastBlock705) s

def repeatPayload (d : Bool) : Option FrameState := do
  let s ← runSlice d .ok
  step .ok 700 s (.mMoveLocal 10 6)

theorem rejected (d : Bool) :
    (second d).isNone = true ∧ (badTarget d).isNone = true ∧
    (repeatPayload d).isNone = true := by
  cases d <;> decide +kernel

#print axioms rejected

#print axioms moved
#print axioms paths
#print axioms success
#print axioms failure
#print axioms delivered
#print axioms absent
end P526
