import Simulation523

namespace P524
open P520 P523

-- A sparse initial bank. A missing read aborts execution. Every
-- successful observation is stable under extension by arbitrary values.
abbrev Bank := Nat → Option Nat
def Ext (x y : Bank) := ∀ i v, x i = some v → y i = some v

structure Obs (α : Type) where
  eval : Bank → Option α
  stable : ∀ {x y a}, Ext x y → eval x = some a → eval y = some a

instance : Pure Obs := ⟨fun a => ⟨fun _ => some a,fun _ h => h⟩⟩
instance : Bind Obs where
  bind f k := ⟨fun x => (f.eval x).bind fun v => (k v).eval x, by
    intro x y a ext h
    cases e : f.eval x with
    | none => simp [e] at h
    | some v =>
      have old : (k v).eval x = some a := by simpa [e] using h
      simpa [f.stable ext e] using (k v).stable ext old⟩

def stop {α : Type} : Obs α := ⟨fun _ => none,fun _ h => nomatch h⟩

inductive Arg where
  | num (v : Nat)
  | reg (r : Nat)

inductive Bin where
  | eq | ne | band | add | checkedAdd

-- Local numbers are namespaced by function. The call graph inside
-- one iteration is non-recursive. 9999 denotes unwind-continue.
structure Frame where
  dst : Nat
  normal : Nat
  cleanup : Nat
  deriving DecidableEq

inductive Op where
  | set (dst : Nat) (a : Arg)
  | bin (dst : Nat) (op : Bin) (a b : Arg)
  | branch (a : Arg) (targets : List (Nat × Nat)) (fallback : Nat)
  | jump (target : Nat)
  | invoke (target : Nat) (frame : Frame)
  | ret (a : Arg)
  | resume
  | load (dst : Nat) (ordering : Arg)
  | cas (dst : Nat) (old new ok fail : Arg)
  | swap (dst : Nat) (new ordering : Arg)
  | wait (v : Arg)
  | wake
  | user (dst : Nat)
  | writeSlot
  | noteFill
  | assumeRef
  | requireEq (a : Arg) (value : Nat)
  | tagExit (tag : Nat)
  | debugRead
  | dispose (site : Nat)
  | reject

abbrev Code := Nat → List Op
structure Input where
  -- The entry test, force test and first futex load.
  a : Nat := 0
  b : Nat := 0
  c : Nat := 0
  reply : Nat := 0
  mode : Nat := 0
  prior : Nat := 1
  won : Bool := false

-- Explicit reference contracts. There are no integer-to-pointer casts.
-- Reads of ordinary local registers use the bank, not these contracts.
structure Contracts where
  wordLive : Bool := true
  slotLive : Bool := true
  callbackLive : Bool := true

structure State where
  regs : Bank := fun _ => none
  stack : List Frame := []
  rows : List Row := []
  loads : Nat := 0
  unwinding : Bool := false
  post : Bool := false
  filled : Bool := false
  drops : List Nat := []
  tag : Nat := 7

def put (s : State) (r v : Nat) : State :=
  { s with regs := fun i => if i == r then some v else s.regs i }

def get (s : State) (a : Arg) : Obs Nat :=
  match a with
  | .num v => pure v
  | .reg i =>
    match s.regs i with
    | some v => pure v
    | none => ⟨fun x => x i,fun ext h => ext i _ h⟩

def emit (s : State) (r : Row) := { s with rows := r :: s.rows }

def binary (op : Bin) (a b : Nat) : Obs Nat :=
  match op with
  | .eq => pure (if a == b then 1 else 0)
  | .ne => pure (if a == b then 0 else 1)
  | .band => pure (a &&& b)
  | .add => pure ((a+b) % 4294967296)
  | .checkedAdd => if a+b < 4294967296 then pure (a+b) else stop

def frames : List Frame := [⟨407,404,406⟩,⟨305,301,302⟩,⟨7,4,15⟩]
def headerState : State := {stack := frames, loads := 3, tag := 9}

-- Live fields include outer drop flags, result and closure option.
def header (x : Nat) : Bank := fun i =>
  match i with
  | 104 => some x
  | 102 | 405 => some 1
  | 12 | 413 | 303 => some 0
  | _ => none

def cut (s : State) : Obs Segment := do
  let x ← get s (.reg 104)
  let force ← get s (.reg 102)
  let available ← get s (.reg 405)
  let result ← get s (.reg 303)
  let outer ← get s (.reg 12)
  let inner ← get s (.reg 413)
  if words.contains x && force == 1 && available == 1 && result == 0 &&
      outer == 0 && inner == 0 && s.stack == frames && s.loads == 3 &&
      !s.post && !s.unwinding && !s.filled && s.tag == 9 && s.drops.isEmpty then
    pure ⟨x,s.rows.reverse⟩
  else stop

def unwindTarget : List Frame → Option (Nat × List Frame)
  | [] => none
  | f :: fs => if f.cleanup == 9999 then unwindTarget fs else some (f.cleanup,fs)

-- Audit the actual ordered drop sites before forgetting them. 200
-- names the CompletionGuard body shared by normal and cleanup drops.
def finish (s : State) (tag : Nat) : Obs Segment :=
  let expected := match tag with
    | 7 => [12]
    | 8 => [402]
    | 9 => [404]
    | 10 => [404,200]
    | 11 => [404,200,703]
    | 12 => [302,406,200]
    | _ => []
  if s.drops == expected then pure ⟨tag,s.rows.reverse⟩ else stop

def exec (prog : Code) (env : Contracts) (i : Input) :
    Nat → List Op → State → Obs Segment
  | 0, _, _ => stop
  | _, [], _ => stop
  | fuel+1, op :: tail, s =>
    let go := exec prog env i fuel
    let jump := fun t st => if t == 101 then cut st else go (prog t) st
    let unwind := fun (st : State) =>
      match unwindTarget st.stack with
      | none => if st.filled then stop else finish st 12
      | some (t,fs) => jump t {st with stack := fs, unwinding := true}
    match op with
    | .debugRead => go tail {s with post := true}
    | .tagExit t => go tail {s with tag := t}
    | .dispose site => go tail {s with drops := site :: s.drops}
    | .reject => stop
    | .set r a => do go tail (put s r (← get s a))
    | .bin r op a b => do go tail (put s r (← binary op (← get s a) (← get s b)))
    | .requireEq a v => do if (← get s a) == v then go tail s else stop
    | .jump t => jump t s
    | .branch a cases' other => do
      let v ← get s a
      jump ((cases'.lookup v).getD other) s
    | .invoke t f => jump t {s with stack := f :: s.stack}
    | .ret a => do
      let v ← get s a
      match s.stack with
      | f :: fs => jump f.normal (put {s with stack := fs} f.dst v)
      | [] =>
        if s.unwinding then stop
        else if v == 1 then finish s 11
        else if v == 0 then finish (emit s (mark 5)) s.tag
        else stop
    | .resume => if s.unwinding then unwind s else stop
    | .load r ord => do
      if !env.wordLive then stop else
      let o ← get s ord
      let v := if s.post then 0 else if s.loads == 0 then i.a else if s.loads == 1 then i.b
        else if s.loads == 2 then i.c else i.reply
      let st := emit (put s r v) (row 0 v 0 0 o 0)
      go tail {st with loads := min 3 (s.loads+1)}
    | .cas r old new ok fail => do
      if !env.wordLive then stop else
      let x ← get s old
      let y ← get s new
      let o ← get s ok
      let f ← get s fail
      let a := row (if i.won then 2 else 1) (if i.won then x else i.reply) x y o f
      go tail (emit (put (put s r (if i.won then 0 else 1)) (r+1000) i.reply) a)
    | .swap r new ord => do
      if !env.wordLive then stop else
      let v ← get s new
      let o ← get s ord
      go tail (emit (put s r i.prior) (row (if s.unwinding then 7 else 3) i.prior 0 v o 0))
    | .wait a => do
      if env.wordLive && (← get s a) == 5 then
        go tail (emit (emit s (mark 8)) (mark 9))
      else stop
    | .wake => if env.wordLive then go tail (emit s (mark 10)) else stop
    | .user r =>
      if !env.callbackLive then stop
      else if i.mode == 2 then unwind s else go tail (put s r i.mode)
    | .writeSlot => if env.slotLive && !s.filled then go tail {s with filled := true, tag := 10} else stop
    | .noteFill => if s.filled then go tail (emit s (mark 4)) else stop
    | .assumeRef => if env.slotLive then go tail s else stop

end P524
