import Syntax525
namespace P525
open P524

-- Interpret one statement or terminator as a list of control effects.
-- Locals and basic blocks are relative to the enclosing function.
-- b = function base, site = full PC. At this boundary addresses are
-- abstract capabilities and only the specialized bindings are supported.
def effects (b site : Nat) (line : Line) : List Op :=
  let loc := fun n => b + n
  let reg := fun n => Arg.reg (loc n)
  let jump := fun n => Op.jump (loc n)
  let callFn := fun fn dst normal cleanup =>
    Op.invoke fn ⟨loc dst,loc normal,loc cleanup⟩
  let forward := fun fn dst normal => Op.invoke fn ⟨loc dst,loc normal,9999⟩
  match line with
  | .mLitFalse a | .mZero a | .mOkRef a _ | .mOkUnit a
  | .mNoneValue a | .mDuration a | .mRelaxed a => [.set (loc a) (.num 0)]
  | .mLitTrue a | .mAcquire a | .mSomeF a _ | .mSomeValue a _
  | .mErr a _ => [.set (loc a) (.num 1)]
  | .mRelease a => [.set (loc a) (.num 2)]
  | .mQueueBit a => [.set (loc a) (.num 4)]
  | .mGet a _ t u => [callFn 500 a t u]
  | .mDisc a v | .mCopyLocal a v | .mSum a v => [.set (loc a) (reg v)]
  | .mMoveLocal a v =>
    if b == 100 || b == 300 then [.set (loc a) (reg v)] else []
  | .mSwitch2 a x t y u f => [.branch (reg a) [(x,loc t),(y,loc u)] (loc f)]
  | .mSwitch3 a x t y u z v f => [.branch (reg a) [(x,loc t),(y,loc u),(z,loc v)] (loc f)]
  | .mSwitchCopy a x t f | .mSwitchMove a x t f => [.branch (reg a) [(x,loc t)] (loc f)]
  | .mGotoBB t => [jump t]
  | .mInitialize a _ _ t u => [callFn 300 a t u]
  | .mTryBranch a v t _ => [.set (loc a) (reg v),jump t]
  | .mUnchecked a _ t u => [callFn 600 a t u]
  | .mFromResidual a _ t _ => [.set (loc a) (.num 1),jump t]
  | .mRet =>
    if [0,300,500,800,1100,1200].contains b then [.ret (reg 0)] else [.ret (.num 0)]
  | .mResume => [.resume]
  | .mDropNormal _ t | .mDropTerminate _ t =>
    if b == 100 then [.dispose 200,forward 200 0 t] else [.dispose site,jump t]
  | .mDropCleanup _ t _ | .mDropOld _ t _ => [.dispose site,jump t]
  | .mLoad a _ o t => [.load (loc a) (reg o),jump t]
  | .mMask a x => [.bin (loc a) .band (reg x) (.num 3)]
  | .mQueued a x => [.bin (loc a) .band (reg x) (.num 4)]
  | .mNonzero a x => [.bin (loc a) .ne (reg x) (.num 0)]
  | .mRunning a x => [.bin (loc a) .eq (reg x) (.num 1)]
  | .mPoisoned a x => [.bin (loc a) .eq (reg x) (.num 2)]
  | .mComplete a x => [.bin (loc a) .eq (reg x) (.num 0)]
  | .mAddRunning a x => [.bin (loc a) .add (.num 1) (reg x)]
  | .mAddQueued a x => [.bin (loc a) .add (reg x) (.num 4)]
  | .mCheckedRunning a x => [.bin (loc a) .checkedAdd (.num 1) (reg x)]
  | .mCheckedQueued a x => [.bin (loc a) .checkedAdd (reg x) (.num 4)]
  | .mClaim a _ x y o f t | .mEnqueue a _ x y o f t =>
    [.cas (loc a) (reg x) (reg y) (reg o) (reg f),jump t]
  | .mFailed a x => [.set (loc a) (.reg (loc x + 1000))]
  | .mGuard _ _ => [.set 150 (.num 2)]
  | .mCellNew _ t _ => [.set 151 (.num 0),jump t]
  | .mDynCall a _ _ t u => [callFn 900 a t u]
  | .mCellGet a _ t _ => [.set (loc a) (.reg 151),jump t]
  | .mGuardSet _ x => [.set 150 (reg x)]
  | .mWait _ _ x _ t => [.wait (reg x),jump t]
  | .mGuardValue a _ => [.set (loc a) (.reg 150)]
  | .mSwap a _ x o t => [.swap (loc a) (reg x) (reg o),jump t]
  | .mWake _ _ t => [.wake,jump t]
  | .mForce a _ _ t u => [.tagExit 8,callFn 400 a t u]
  | .mCompleted a _ t u => [callFn 800 a t u]
  | .mCall a _ _ t u => [.set 102 (.num 1),.tagExit 9,callFn 100 a t u]
  | .mInitialized a _ t =>
    (if b == 600 then [.debugRead] else []) ++ [forward 1100 a t]
  | .mGetRef a _ t => [forward 600 a t]
  | .mRawPtr _ _ t | .mRawSlot _ _ t _ | .mWord _ _ t _ => [jump t]
  | .mAssumeRef _ _ t => [.assumeRef,jump t]
  | .mUser a _ t => [.user (loc a),jump t]
  | .mWrite _ _ _ t _ => [.writeSlot,jump t]
  | .mNote _ _ t _ => [.noteFill,jump t]
  | .mStoreResult _ x => [.set 303 (reg x)]
  | .mPoison a _ t => [forward 1300 a t]
  | .mTake a _ t => [.set (loc a) (.reg 405),.set 405 (.num 0),jump t]
  | .mUnwrap _ x t => [.requireEq (reg x) 1,jump t]
  | .mApplyInit a _ _ t => [forward 700 a t]
  | .mCellSet _ _ t => [.set 151 (.num 2),jump t]
  | .mTest a _ t => [forward 1200 a t]
  | .mOuterTest a _ t => [forward 800 a t]
  | .mSetPoison a _ t => [forward 1000 a t]
  | .mAssertRunning _ _ t | .mAssertQueued _ _ t
  | .mAssertAlign _ _ t | .mAssertNonNull _ t => [jump t]
  | .mPtrCast _ _ | .mAddr _ _ | .mAlign _ | .mMaskPtr _ _ _
  | .mAligned _ _ | .mBoth _ _ | .mNegate _ _ => [.assumeRef]
  | .mDead | .mFormatPanic _ _ | .mPanicFmt _ _ | .mPanicRunning _ | .mPanicInit _ => [.reject]
  -- Non-scalar bindings, capture paths, and payload moves.
  | .mSomeRef _ _ | .mResidual _ _ | .mWordRef _ _ | .mState _ _ _ | .mInner _ _
  | .mBorrow _ _ | .mTuple _ _ | .mCellRef _ _ | .mGuardWord _ _ | .mSlot _ _
  | .mOnce _ _ | .mBorrowMut _ _ | .mCapture _ _ _ _ _ | .mInnerOnce _ _
  | .mAdapter _ _ | .mCast _ _ | .mDeref _ _ | .mUserFn _ _ | .mErrPayload _ _
  | .mResultRef _ _ | .mPayload _ _ | .mSlotRef _ _ | .mSlotMut _ _ | .mLockRef _ _
  | .mNestedWord _ _ | .mOptionRef _ _ | .mCell _ _ | .mPoisonRef _ _ => []

def denote (pc : Nat) (lines : List Line) : List Op :=
  lines.flatMap (effects (pc / 100 * 100) pc)

-- Header and closing brace use the same leading byte and LF encoding
-- as spell. The header records the local block number and cleanup flag.
def blockBytes (pc : Nat) (cleanup : Bool) (lines : List Line) : List Nat :=
  let n := decimal 316797326746210 (pc % 100)
  let head := if cleanup then
      n * 5192296858534827628530496329220096 + 652237003876141166948031232244490
    else n * 4294967296 + 975207178
  head :: (lines.map spell ++ [316797326753034])

def Certified (target : Code) (pc : Nat) (cleanup : Bool) (lines : List Line)
    (raw : List Nat) : Prop :=
  blockBytes pc cleanup lines = raw ∧ denote pc lines = target pc

end P525
