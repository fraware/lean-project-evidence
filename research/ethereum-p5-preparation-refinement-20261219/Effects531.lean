import Lease531
namespace Effects531
open Lease531

-- Byte operations in one synchronous invocation. Expand wide operations into
-- consecutive bytes. Every store must name an exclusive mapped byte.
abbrev Memory := Nat → Option UInt8

structure Access where
  key : Key
  reader : Bool
  readable : Nat → Bool
  exclusive : Nat → Bool

inductive Op where
  | read (address : Nat) (expected : UInt8)
  | write (address : Nat) (value : UInt8)
  | lifetime (e : Event)

structure State where
  mem : Memory
  life : Life

def allowed (a : Access) (p : Nat) : Bool :=
  a.exclusive p && (p < a.key.base || a.key.base + a.key.size ≤ p) && p < 2^64

def put (m : Memory) (p : Nat) (v : UInt8) : Memory :=
  fun i => if i = p then some v else m i

def tick (a : Access) (s : State) : Op → Option State
  | .read p v =>
      if a.readable p && p < 2^64 && s.mem p == some v then some s else none
  | .write p v =>
      if allowed a p && (s.mem p).isSome then some { s with mem := put s.mem p v } else none
  | .lifetime e =>
      if e.2 = (if a.reader then 2 else 4) then none else
        (step s.life e).map fun l => { s with life := l }

def execute (a : Access) (s : State) : List Op → Option State
  | [] => some s
  | x::xs => (tick a s x).bind fun t => execute a t xs

def Frame (a : Access) (s t : State) : Prop :=
  held a.key a.reader t.life ∧ (∀ p, allowed a p = false → t.mem p = s.mem p) ∧
  ∀ p, (t.mem p).isSome = (s.mem p).isSome

theorem single {a : Access} {s t : State} {x : Op}
    (h : held a.key a.reader s.life) (ok : tick a s x = some t) : Frame a s t := by
  cases x with
  | read p v =>
    simp only [tick] at ok
    split at ok
    · cases ok
      exact ⟨h,fun _ _ => rfl,fun _ => rfl⟩
    · contradiction
  | write p v =>
    simp only [tick] at ok
    split at ok
    · rename_i test
      obtain ⟨yes,present⟩ := Bool.and_eq_true_iff.mp test
      cases ok
      refine ⟨h,?_,?_⟩
      · intro i no
        have ne : i ≠ p := by intro e; subst i; simp [yes] at no
        simp [put,ne]
      · intro i
        by_cases e : i = p
        · subst i; simp [put,present]
        · simp [put,e]
    · contradiction
  | lifetime e =>
    simp only [tick] at ok
    by_cases keep : e.2 = (if a.reader then 2 else 4)
    · simp [keep] at ok
    · rw [ite_eq_right keep] at ok
      cases st : step s.life e with
      | none => simp [st] at ok
      | some z =>
        simp only [st,Option.map_some,Option.some.injEq] at ok
        subst t
        exact ⟨retain h st keep,fun _ _ => rfl,fun _ => rfl⟩

theorem preserves {a : Access} {s t : State} {xs : List Op}
    (h : held a.key a.reader s.life) (ok : execute a s xs = some t) : Frame a s t := by
  induction xs generalizing s with
  | nil =>
    simp [execute] at ok
    subst t
    exact ⟨h,fun _ _ => rfl,fun _ => rfl⟩
  | cons x xs ih =>
    cases st : tick a s x with
    | none => simp [execute,st] at ok
    | some z =>
      obtain ⟨live,eq,mp⟩ := single h st
      obtain ⟨last,e,m⟩ := ih live (by simpa [execute,st] using ok)
      exact ⟨last,fun p n => (e p n).trans (eq p n),fun p => (m p).trans (mp p)⟩

theorem throughout {a : Access} {s t : State} (xs ys : List Op)
    (h : held a.key a.reader s.life) (ok : execute a s (xs ++ ys) = some t) :
    ∃ z, execute a s xs = some z ∧ Frame a s z ∧ execute a z ys = some t := by
  have splitRun : ∀ u, execute a u (xs ++ ys) =
      (execute a u xs).bind (fun v => execute a v ys) := by
    clear ok
    induction xs with
    | nil => intro u; rfl
    | cons x xs ih =>
      intro u
      cases op : tick a u x with
      | none => simp [execute,op]
      | some v => simpa [execute,op] using ih v
  rw [splitRun] at ok
  cases st : execute a s xs with
  | none => simp [st] at ok
  | some z => exact ⟨z,rfl,preserves h st,by simpa [st] using ok⟩

theorem protectedByte {a : Access} {s t : State} {p : Nat}
    (f : Frame a s t) (lo : a.key.base ≤ p) (hi : p < a.key.base + a.key.size) :
    t.mem p = s.mem p := f.2.1 p (by simp [allowed,Nat.not_lt.mpr lo,Nat.not_le.mpr hi])

def test : Access := ⟨sample,true,fun _ => true,fun p => p == 4096 || p == 8192⟩
def start : State := ⟨fun p => if p < 9000 then some 0 else none,.live sample .active .done⟩

theorem controls :
    (execute test start [.write 8192 7, .read 8192 7]).isSome = true ∧
    (execute test start [.write 4096 1, .write 4096 0]).isSome = false ∧
    (execute test start [.lifetime (sample,2)]).isSome = false ∧
    (execute test start [.lifetime (sample,5)]).isSome = false ∧
    (execute test start [.read 4096 1]).isSome = false ∧
    (execute test start [.write 4104 1]).isSome = false := by decide +kernel

#print axioms single
#print axioms preserves
#print axioms throughout
#print axioms protectedByte
#print axioms controls
end Effects531
