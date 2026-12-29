import Reach535

namespace NativeRustcX64.Sym.Order536
open Route534
set_option maxHeartbeats 6000000
-- A route is relative to the selected host, including its loaded addresses.
set_option linter.concreteInstances false
variable [Host]

abbrev Leg := MachineState → MachineState → Prop
abbrev Post := MachineState → Prop

-- Each suffix starts in exactly the state produced by the previous transition.
def walk : List Leg → Post → Post
  | [], R => R
  | leg :: rest, R => fun st =>
    Eventually (step1 Host.exe) (fun u => leg st u ∧ walk rest R u) st

theorem finish {R : Post} (st : MachineState) (h : R st) : walk [] R st := h

theorem chain {xs ys : List Leg} {R T : Post} {st : MachineState}
    (h : walk xs R st) (cont : ∀ u, R u → walk ys T u) : walk (xs ++ ys) T st := by
  induction xs generalizing st with
  | nil => exact cont st h
  | cons leg rest ih =>
    rw [walk] at h
    rw [List.cons_append,walk]
    exact Eventually.bind h fun u hu => .done _ ⟨hu.1,ih hu.2⟩

theorem erase {xs : List Leg} {R : Post} {st : MachineState}
    (h : walk xs R st) : Eventually (step1 Host.exe) R st := by
  induction xs generalizing st with
  | nil => exact .done _ h
  | cons leg rest ih =>
    rw [walk] at h
    exact Eventually.bind h fun u hu => ih hu.2

def blockAt (cap k : Nat) (ds : List Directive) (s : SState) (x : Exit) : Leg := fun st u =>
  st.pc = Host.addrOf k ∧ ds.IsInfixAt Host.prog k ∧
  ∃ (e : Env) (t : SState), e.WF ∧ e.mem0 = st.data.dmem ∧ Match e s st.data ∧
    exec ds s = some (t,x) ∧ Match e t u.data ∧
    PcOk e x (Host.addrOf (k + ds.length)) u ∧
    SameOutside st.data.dmem u.data.dmem (P533.stack cap e)

abbrev block (k : Nat) (ds : List Directive) (s : SState) (x : Exit) := blockAt 1056 k ds s x

def invoke (l : Label) (next : Int64) (P : MachineData → Prop)
    (Q : MachineData → MachineData → Prop) : Leg := fun st u =>
  st.pc = Labels.label l ∧ retOf st.data = next ∧ P st.data ∧
  u.pc = next ∧ rspOf u.data = rspOf st.data + 8#64 ∧ Q st.data u.data

variable {env : Env} {ds : List Directive} {k : Nat} {S S' : SState} {x : Exit}
  {R : Post} {rest : List Leg}

theorem runAt {cap : Nat} {st : MachineState}
    (member : ∀ e, Route534.checked e (P533.stack cap e) ds S)
    (hk : ds.IsInfixAt Host.prog k) (hx : exec ds S = some (S', x))
    (hwf : env.WF) (hret : ∀ l, x = .call l → env.ret = (Host.addrOf (k + ds.length)).toBitVec)
    (hpc : st.pc = Host.addrOf k) (hm : Match env S st.data)
    (base : env.mem0 = st.data.dmem)
    (cont : ∀ (u : MachineState), Match env S' u.data → PcOk env x (Host.addrOf (k + ds.length)) u →
      walk rest R u) :
    walk (blockAt cap k ds S x :: rest) R st := by
  have route : Route (P533.stack cap env)
      (fun u => Match env S' u.data ∧ PcOk env x (Host.addrOf (k + ds.length)) u) st := by
    obtain ⟨m,pc⟩ := st
    change pc = Host.addrOf k at hpc
    subst pc
    refine Route.block (ds := ds) (i := ds.length) (member env)
      (Nat.le_refl _) ?_ hwf hm (fun a _ => congrArg (fun mem : DataMem => mem.get? a) base) ?_ ?_
    · rwa [List.take_length]
    · intro t l eq
      rw [List.take_length,hx] at eq
      cases eq
      rw [List.take_length]
      exact hret _ rfl
    · intro t y eq u matched pcOk
      rw [List.take_length,hx] at eq
      cases eq
      rw [List.take_length] at pcOk
      exact .stop ⟨matched,pcOk⟩
  rw [walk]
  refine Eventually.bind (execution (initial := st.data.dmem) route (fun _ _ => rfl)) ?_
  rintro u ⟨⟨matched,pcOk⟩,same⟩
  exact .done _ ⟨⟨hpc,hk,env,S',hwf,base,hm,hx,matched,pcOk,same⟩,cont u matched pcOk⟩

theorem runCall {l : Label} {next : Int64} {st : MachineState} {P : MachineData → Prop}
    {Q : MachineData → MachineData → Prop}
    (hpc : PcOk env (.call l) next st) (hspec : Spec (Labels.label l) P Q) (hP : P st.data)
    (cont : ∀ (u : MachineState), u.pc = next → rspOf u.data = rspOf st.data + 8#64 → Q st.data u.data →
      walk rest R u) :
    walk (invoke l next P Q :: rest) R st := by
  rw [walk]
  refine call_then (env := env) hpc hspec hP ?_
  intro u pc sp post
  exact .done _ ⟨⟨hpc.1,hpc.2,hP,pc,sp,post⟩,cont u pc sp post⟩

-- Inline a subroute using the same actual caller continuation and return slot.
theorem dive {l : Label} {next : Int64} {st : MachineState} {P : MachineData → Prop}
    {Q : MachineData → MachineData → Prop} {steps : List Leg}
    (hpc : PcOk env (.call l) next st)
    (callee : ∀ m, P m → walk steps
      (fun u => u.pc = retOf m ∧ rspOf u.data = rspOf m + 8#64 ∧ Q m u.data)
      ⟨m, Labels.label l⟩)
    (pre : P st.data)
    (cont : ∀ (u : MachineState), u.pc = next → rspOf u.data = rspOf st.data + 8#64 →
      Q st.data u.data → walk rest R u) :
    walk (steps ++ rest) R st := by
  have reached := callee st.data pre
  have same : (⟨st.data, Labels.label l⟩ : MachineState) = st := by rw [← hpc.1]
  rw [same] at reached
  exact chain reached fun u h => cont u (h.1.trans hpc.2) h.2.1 h.2.2

-- Splitting at any checkpoint retains a continuation over the very same state.
theorem factor (xs ys : List Leg) (post : Post) :
    walk (xs ++ ys) post = walk xs (walk ys post) := by
  induction xs with
  | nil => rfl
  | cons leg rest ih =>
    simp only [List.cons_append,walk,ih]

end NativeRustcX64.Sym.Order536

#print axioms NativeRustcX64.Sym.Order536.chain
#print axioms NativeRustcX64.Sym.Order536.erase
#print axioms NativeRustcX64.Sym.Order536.runAt
#print axioms NativeRustcX64.Sym.Order536.runCall
#print axioms NativeRustcX64.Sym.Order536.dive
#print axioms NativeRustcX64.Sym.Order536.factor
