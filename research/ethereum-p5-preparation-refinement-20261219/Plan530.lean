import Origin530
namespace Plan530
open Session530 Translate529 Machine530 P521

-- The two free intervals admit failed initializations, waiter work and
-- other ledger operations. Neither interval has a payload-transfer primitive.
abbrev Extra := Sum Input Ledger529.Op
def lower : Extra → Command
  | .inl (i,t,p) => .atomic i t p
  | .inr op => .ledger op

structure Plan where
  setup : List Extra
  writer : Nat
  releaseId : Nat
  betweenCalls : List Extra
  reader : Nat
  readId : Nat
  sourceId : Nat
  active : List Ledger529.Op

def request (z : Plan) (h : Handle) : Request :=
  ⟨z.setup.map lower ++ (.finish z.releaseId z.writer h :: z.betweenCalls.map lower),
    z.reader,z.readId,z.sourceId,z.active⟩

theorem excluded {i t : Nat} {h : Handle} (xs : List Extra) :
    Command.finish i t h ∉ xs.map lower := by
  intro mem
  obtain ⟨x,_,eq⟩ := List.mem_map.mp mem
  rcases x with ⟨i,t,p⟩ | op <;> contradiction

def Transfer (z : Plan) (s : State) :=
  ∃ a ∈ s.rows, a.thread = z.reader ∧ a.stamp = z.readId ∧ a.op = .load ∧
    ∃ w ∈ graph s, w.tick = z.releaseId ∧ w.tid = z.writer ∧
      rf w (emit s.val a) ∧ sw w (emit s.val a) ∧ HB (graph s) w (emit s.val a) ∧
      ∀ y ∈ graph s, rf y (emit s.val a) → y = w

theorem bound {l : Ledger529.Ledger} {p n k : Nat} {s : State} (z : Plan)
    (ok : Session530.check l p n k (request z (handle l p n k)) = some s) :
    Transfer z s := by
  obtain ⟨_,_,_,_,a,ha,stamp,thread,read,w,hw,rfw,zero,sync,hb,uniq⟩ := Session530.sound ok
  have move := Origin530.payload ok hw rfw.1 zero
  rw [request] at move
  rcases List.mem_append.mp move with bad | good
  · exact False.elim (excluded _ bad)
  rcases List.mem_cons.mp good with equal | bad
  · have ids := Command.finish.inj equal
    exact ⟨a,ha,thread,stamp,read,w,hw,ids.1,ids.2.1,rfw,sync,hb,uniq⟩
  · exact False.elim (excluded _ bad)

def trialPlan : Plan :=
  ⟨[.inl (1,5,.cas 3 1 true 0)],5,2,[],6,3,2,[]⟩

theorem nonempty : ∃ s, Transfer trialPlan s := by
  have ok : (Session530.check initial 8 2 3
      (request trialPlan (handle initial 8 2 3))).isSome = true := by decide +kernel
  obtain ⟨s,h⟩ := Option.isSome_iff_exists.mp ok
  exact ⟨s,bound trialPlan h⟩

#print axioms excluded
#print axioms bound
#print axioms nonempty
end Plan530
