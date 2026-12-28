import Nested533
import Loop533
namespace NativeRustcX64.Sym.Route534
set_option maxHeartbeats 6000000

abbrev Region := BitVec 64 → Prop
def checked (e : Env) (r : Region) (ds : List Directive) (s : SState) :=
  (((ds,s) ∈ P533.group0 ∧ ∀ a, P533.stack 1056 e a → r a) ∨
   ((ds,s) ∈ P533.group1 ∧ ∀ a, P533.stack 128 e a → r a) ∨
   ((ds,s) ∈ P533.group2 ∧ ∀ a, P533.stack 224 e a → r a) ∨
   ((ds,s) ∈ Cuts533.loopBlocks ∧ ∀ a, Cuts533.stack e a → r a))

theorem bounded {e : Env} {r : Region} {ds : List Directive} {s : SState}
    {i : Nat} (hi : i ≤ ds.length) (h : checked e r ds s) :
    ∃ t x, exec (ds.take i) s = some (t,x) ∧ ∀ a, Written e t a → r a := by
  rcases h with ⟨mem,sub⟩ | ⟨mem,sub⟩ | ⟨mem,sub⟩ | ⟨mem,sub⟩
  · obtain ⟨t,x,hx,safe⟩ := P533.every P533.check0 mem i hi
    exact ⟨t,x,hx,fun a w => sub a (P533.covered safe w)⟩
  · obtain ⟨t,x,hx,safe⟩ := P533.every P533.check1 mem i hi
    exact ⟨t,x,hx,fun a w => sub a (P533.covered safe w)⟩
  · obtain ⟨t,x,hx,safe⟩ := P533.every P533.check2 mem i hi
    exact ⟨t,x,hx,fun a w => sub a (P533.covered safe w)⟩
  · obtain ⟨t,x,hx,safe⟩ := Cuts533.every Cuts533.checked mem i hi
    exact ⟨t,x,hx,fun a w => sub a (Cuts533.covered safe w)⟩

-- A finite continuation tree. Children need only handle states matching the
-- exact symbolic post-state and the concrete transfer (including call/ret).
inductive Route [Host] (r : Region) (post : MachineState → Prop) : MachineState → Prop
  | stop {st} (done : post st) : Route r post st
  | block {e : Env} {ds : List Directive} {s : SState} {m : MachineData} {k i : Nat}
      (member : checked e r ds s) (hi : i ≤ ds.length)
      (placed : (ds.take i).IsInfixAt Host.prog k)
      (wf : e.WF) (hm : Match e s m) (anchor : SameOutside m.dmem e.mem0 r)
      (ret : ∀ t l, exec (ds.take i) s = some (t,.call l) →
        e.ret = (Host.addrOf (k + (ds.take i).length)).toBitVec)
      (next : ∀ t x, exec (ds.take i) s = some (t,x) →
        ∀ st : MachineState, Match e t st.data → PcOk e x (Host.addrOf (k + (ds.take i).length)) st →
        Route r post st) : Route r post ⟨m,Host.addrOf k⟩

def Claim : Prop := ∀ [Host] {r : Region} {post : MachineState → Prop} {st : MachineState},
  Route r post st → ∀ {initial : DataMem}, SameOutside initial st.data.dmem r →
    Eventually (step1 Host.exe) (fun u => post u ∧ SameOutside initial u.data.dmem r) st

theorem execution : Claim := by
  intro host r post st route
  induction route with
  | stop done => intro initial same; exact .done _ ⟨done,same⟩
  | block member hi placed wf hm anchor ret _ ih =>
    intro initial same
    obtain ⟨t,x,hx,safe⟩ := bounded hi member
    refine exec_then placed hx wf ?_ hm ?_
    · intro l eq
      subst x
      exact ret t l hx
    · intro u matchU pc
      apply ih t x hx u matchU pc
      intro a outside
      exact (matchU.sameOutside wf a (fun w => outside (safe a w))).trans
        ((anchor a outside).trans (same a outside))

-- Independent segments compose even when they have different writable
-- regions. The ambient region only needs to contain each local footprint.
def Bind : Prop := ∀ [Host] {small big : Region} {mid post : MachineState → Prop}
    {st : MachineState}, (∀ a, small a → big a) → Route small mid st →
    (∀ u, mid u → Route big post u) → Route big post st

theorem bindRoute : Bind := by
  intro host small big mid post st sub route tail
  induction route with
  | stop done => exact tail _ done
  | block member hi placed wf hm anchor ret _ ih =>
    refine .block ?_ hi placed wf hm ?_ ret ih
    · rcases member with ⟨mem,h⟩ | ⟨mem,h⟩ | ⟨mem,h⟩ | ⟨mem,h⟩
      · exact .inl ⟨mem,fun a p => sub a (h a p)⟩
      · exact .inr (.inl ⟨mem,fun a p => sub a (h a p)⟩)
      · exact .inr (.inr (.inl ⟨mem,fun a p => sub a (h a p)⟩))
      · exact .inr (.inr (.inr ⟨mem,fun a p => sub a (h a p)⟩))
    · exact fun a h => anchor a (fun p => h (sub a p))

def Ranked : Prop := ∀ [Host] {r : Region} {post : MachineState → Prop}
    (inv : Nat → MachineState → Prop),
    (∀ n st, inv n st → Route r (fun u => post u ∨ ∃ j < n, inv j u) st) →
    ∀ n st, inv n st → Route r post st

theorem iterate : Ranked := by
  intro host r post inv body n
  induction n using Nat.strongRecOn with
  | ind n ih =>
    intro st start
    refine bindRoute (fun _ p => p) (body n st start) ?_
    intro u exit
    rcases exit with done | ⟨j,lt,next⟩
    · exact .stop done
    · exact ih j lt u next

def LoopClaim : Prop := ∀ [Host] {r : Region} {post : MachineState → Prop}
    (inv : Nat → MachineState → Prop),
    (∀ n st, inv n st → Route r (fun u => post u ∨ ∃ j < n, inv j u) st) →
    ∀ n (st : MachineState), inv n st →
    Eventually (step1 Host.exe) (fun u => post u ∧ SameOutside st.data.dmem u.data.dmem r) st

theorem loopExecution : LoopClaim := by
  intro host r post inv body n st start
  exact execution (iterate inv body n st start) (fun _ _ => rfl)

#print axioms bindRoute
#print axioms iterate
#print axioms loopExecution
#print axioms bounded
#print axioms execution
end NativeRustcX64.Sym.Route534
