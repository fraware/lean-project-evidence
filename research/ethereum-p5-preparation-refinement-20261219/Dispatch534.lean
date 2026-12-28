import Mir534
namespace Dispatch534
open P525 Mir534
set_option maxHeartbeats 10000000
set_option maxRecDepth 8192

-- Interpret the force-enabled branch of Once::call from bb1 until the
-- first atomic request, completed return, or wait. _4 is unchanged up to
-- CAS block entry. _7 and _9 are immutable on this path.
inductive Exit where
  | done
  | wait
  | atomic (pc expected desired : Nat)
  deriving DecidableEq

def branch : Nat → List Line
  | 1 => fastBlock101
  | 2 => fastBlock102
  | 3 => fastBlock103
  | 4 => fastBlock104
  | 7 => fastBlock107
  | 8 => fastBlock108
  | 9 => fastBlock109
  | 16 => fastBlock116
  | 18 => fastBlock118
  | 21 => fastBlock121
  | 24 => fastBlock124
  | _ => []

def execute (a : Nat) : Nat → Nat → Nat → Option Exit
  | 0, _, _ => none
  | fuel+1, pc, r15 =>
    let state := a &&& 3
    let queued := a &&& 4
    let jump := fun target => execute a fuel target r15
    match branch pc with
    | [.mCopyLocal 8 4,.mMask 7 8,.mCopyLocal 11 4,.mQueued 10 11,.mNonzero 9 10,
       .mSwitch3 7 0 c 2 p 3 i other] =>
        jump (if state = 0 then c else if state = 2 then p else if state = 3 then i else other)
    | [.mRunning 34 7,.mSwitchMove 34 0 no yes] => jump (if state = 1 then yes else no)
    | [.mSwitchCopy 9 0 no yes] => jump (if queued = 0 then no else yes)
    | [.mSwitchCopy 2 0 _ yes] => jump yes
    | [.mQueueBit 15,.mGotoBB target] => execute a fuel target 4
    | [.mZero 15,.mGotoBB target] => execute a fuel target 0
    | [.mAddRunning 14 15,.mWordRef 17 1,.mCopyLocal 18 4,.mAcquire 19,
       .mAcquire 20,.mClaim 16 17 18 14 19 20 10] => some (.atomic (100+pc) a (1+r15))
    | [.mAddQueued 4 4,.mWordRef 37 1,.mCopyLocal 38 4,.mRelaxed 39,
       .mAcquire 40,.mEnqueue 36 37 7 38 39 40 19] => some (.atomic (100+pc) state (a+4))
    | [.mWordRef 44 1,.mCopyLocal 45 4,.mDuration 46,.mWait 43 44 45 46 22] => some .wait
    | [.mRet] => some .done
    | _ => none

def expected (a : Nat) : Exit :=
  if a = 0 ∨ a = 4 then .done else if a = 5 then .wait else
  if a = 1 then .atomic 118 1 5 else .atomic 109 a (if a < 4 then 1 else 5)

theorem dispatch : ∀ a : Fin 8, execute a.val 5 1 0 = some (expected a.val) := by
  decide +kernel

-- Both outcomes of each CAS, including spurious failure, preserve the
-- operands computed along the control path and choose the correct successor.
def agrees (a : Nat) (won : Bool) : Bool :=
  match execute a 5 1 0 with
  | none => false
  | some (.atomic pc old new) =>
    decide (evalBlock a won (code pc) =
      some ⟨.cas old new won,if pc = 109 then 16 else 36,if pc = 109 then 10 else 19⟩)
  | some _ => true

theorem operands : ∀ a : Fin 8, agrees a.val true = true ∧ agrees a.val false = true := by
  decide +kernel

#print axioms dispatch
#print axioms operands
end Dispatch534
