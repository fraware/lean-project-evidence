import Publication511

namespace P511.Futex
open P510 (Guest Buffer Layout Valid)

/-- Successful atomic actions on one static get_or_init path.
    Failed CAS, polling, wakeups and unrelated CPU steps stutter.
    The slot write is distinct from the guard's release swap. -/
inductive Local where
  | free (poisoned : Bool)
  | running (owner : Nat) (queued : Bool)
  | allocated (owner : Nat) (queued : Bool) (b : Buffer)
  | written (owner : Nat) (queued : Bool) (b : Buffer)
  | complete (b : Buffer)

def word : Local → Nat
  | .free p => if p then 2 else 3
  | .running _ q | .allocated _ q _ | .written _ q _ => if q then 5 else 1
  | .complete _ => 0

def slot : Local → Option Buffer
  | .written _ _ b | .complete b => some b
  | _ => none

def project : Local → State
  | .free _ => .idle
  | .running t _ => .building t
  | .allocated t _ b | .written t _ b => .owned t b
  | .complete b => .ready b

theorem visibility (s : Local) :
    (if word s = 0 then slot s else none) = root (project s) := by
  cases s with
  | free p => cases p <;> rfl
  | running _ q | allocated _ q _ | written _ q _ => cases q <;> rfl
  | complete _ => rfl

variable {M : Type}

inductive Action (g : Guest) (ops : Ops M) : Local → Event → Local → Prop where
  | cas (t : Nat) (p : Bool) : Action g ops (.free p) (.beginInit t) (.running t false)
  | alloc (t : Nat) (q : Bool) (b : Buffer) (hl : Layout g b)
      (hw : b.words = prepare ops g.code) :
      Action g ops (.running t q) (.allocate t) (.allocated t q b)
  | panic (t : Nat) (q : Bool) :
      Action g ops (.running t q) (.panicInit t) (.free true)
  | unwind (t : Nat) (q : Bool) (b : Buffer) :
      Action g ops (.allocated t q b) (.panicInit t) (.free true)
  | queue (t u : Nat) :
      Action g ops (.running t false) (.waitFor u) (.running t true)
  | queueAlloc (t u : Nat) (b : Buffer) :
      Action g ops (.allocated t false b) (.waitFor u) (.allocated t true b)
  | queueWritten (t u : Nat) (b : Buffer) :
      Action g ops (.written t false b) (.waitFor u) (.written t true b)
  | write (t : Nat) (q : Bool) (b : Buffer) :
      Action g ops (.allocated t q b) (.waitFor t) (.written t q b)
  | release (t : Nat) (q : Bool) (b : Buffer) :
      Action g ops (.written t q b) (.publish t) (.complete b)
  | acquire (t : Nat) (s : Local) (b : Buffer) (hc : word s = 0) (hs : slot s = some b) :
      Action g ops s (.read t b) s
  | pause (t : Nat) (s : Local) : Action g ops s (.waitFor t) s
  | reject (t : Nat) (s : Local) : Action g ops s (.reject t) s

inductive History (g : Guest) (ops : Ops M) : Local → List Event → Local → Prop where
  | nil (s : Local) : History g ops s [] s
  | cons {s m z : Local} {e : Event} {es : List Event} :
      Action g ops s e m → History g ops m es z → History g ops s (e :: es) z

variable {g : Guest} {ops : Ops M} {s z : Local} {e : Event} {es : List Event}

theorem completed {b : Buffer} (hc : word s = 0) (hs : slot s = some b) :
    s = .complete b := by
  cases s with
  | free _ | running _ _ | allocated _ _ _ => simp [slot] at hs
  | written _ q _ => cases q <;> simp [word] at hc
  | complete x => exact congrArg Local.complete (Option.some.inj hs)

theorem simulation (a : Action g ops s e z) : Step g ops (project s) e (project z) := by
  cases a with
  | cas t _ => exact .start t
  | alloc t _ b hl hw => exact .allocate t b hl hw
  | panic t _ => exact .abort t
  | unwind t _ b => exact .drop t b
  | queue t u => exact .waitFor u (.building t)
  | queueAlloc t u b | queueWritten t u b => exact .waitFor u (.owned t b)
  | write t _ b => exact .waitFor t (.owned t b)
  | release t _ b => exact .publish t b
  | acquire t x b hc hs =>
    rw [completed hc hs]
    exact .read t b
  | pause t x => exact .waitFor t (project x)
  | reject t x => exact .reject t (project x)

theorem refine_history (h : History g ops s es z) : Trace g ops (project s) es (project z) := by
  induction h with
  | nil => exact .nil _
  | cons a _ ih => exact .cons (simulation a) ih

theorem retention {b : Buffer} (size : g.code.length ≤ 2^34)
    (past : History g ops (.free false) es s) (hc : word s = 0) (hs : slot s = some b)
    {future : List Event} (later : History g ops s future z) :
    Valid g b ∧ slot z = some b ∧ word z = 0 ∧ ∀ t, Event.publish t ∉ future := by
  obtain rfl := completed hc hs
  have hv := trace_safe size (by trivial) (refine_history past)
  obtain ⟨hz, hn⟩ := lifetime (b := b) (by rfl) (refine_history later)
  rw [← visibility] at hz
  split at hz
  · exact ⟨hv, hz, by assumption, hn⟩
  · contradiction

theorem early_read_impossible (t u : Nat) (q : Bool) (b c : Buffer) :
    ¬ Action g ops (.written t q b) (.read u c) z := by
  intro a
  have h := (acquired (simulation a)).1
  simp [project, root] at h

#print axioms visibility
#print axioms completed
#print axioms simulation
#print axioms refine_history
#print axioms retention
#print axioms early_read_impossible
end P511.Futex
