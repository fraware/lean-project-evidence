import Entry529
import Session530
namespace Unified530
open NativeRustcVm NativeVm.Transcript NativeVm.Entry
open P510 P511 P511.Futex P512 P513 P514 P515 P516 P517 P518
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192

-- A schedule permits repeated initialization and independent region order.
-- The four operations share the call's actual descriptor and source slices.
inductive Region where
  | header | input | program | scratch
  deriving DecidableEq

def data (c : Call) (b : Buffer) : Region → Writes
  | .header => P517.words c.ctx (ten c b)
  | .input => P517.bytes c.proof.addr.toBitVec c.bytes
  | .program => P517.words b.base b.words
  | .scratch => P517.words c.scratch.addr (List.replicate c.count.toNat 0)

def allRegions := [Region.header,.input,.program,.scratch]

def initialized (c : Call) (b : Buffer) (ops : List Region) : Writes :=
  (ops.flatMap (data c b)).reverse

theorem member {c : Call} {b : Buffer} {q : P517.Addr × UInt8} :
    q ∈ P517.init c b ↔ ∃ r, q ∈ data c b r := by
  simp only [P517.init,List.mem_append]
  constructor
  · rintro (((h | h) | h) | h)
    · exact ⟨.header,h⟩
    · exact ⟨.input,h⟩
    · exact ⟨.program,h⟩
    · exact ⟨.scratch,h⟩
  · rintro ⟨r,h⟩
    cases r with
    | header => exact .inl (.inl (.inl h))
    | input => exact .inl (.inl (.inr h))
    | program => exact .inl (.inr h)
    | scratch => exact .inr h

theorem covered {c : Call} {b : Buffer} {ops : List Region}
    (complete : allRegions.all (fun r => ops.contains r) = true)
    (q : P517.Addr × UInt8) :
    q ∈ initialized c b ops ↔ q ∈ P517.init c b := by
  rw [initialized,List.mem_reverse,List.mem_flatMap,member]
  constructor
  · rintro ⟨r,_,h⟩
    exact ⟨r,h⟩
  · rintro ⟨r,h⟩
    have hr : r ∈ allRegions := by cases r <;> decide
    have inside : r ∈ ops := by simpa using List.all_eq_true.mp complete r hr
    exact ⟨r,inside,h⟩

theorem agree {xs : Writes} {p : P517.Addr} {u v : UInt8}
    (nd : (xs.map Prod.fst).Nodup) (a : (p,u) ∈ xs) (b : (p,v) ∈ xs) : u = v := by
  induction xs with
  | nil => contradiction
  | cons pair rest ih =>
    rw [List.map_cons,List.nodup_cons] at nd
    rcases List.mem_cons.mp a with ha | ha <;> rcases List.mem_cons.mp b with hb | hb
    · exact (Prod.mk.inj (ha.trans hb.symm)).2
    · subst pair
      exact False.elim (nd.1 (List.mem_map.mpr ⟨_,hb,rfl⟩))
    · subst pair
      exact False.elim (nd.1 (List.mem_map.mpr ⟨_,ha,rfl⟩))
    · exact ih nd.2 ha hb

theorem lastCopy {xs : Writes} (prior : Writes) {p : P517.Addr} {v : UInt8}
    (hit : (p,v) ∈ xs) (same : ∀ u, (p,u) ∈ xs → u = v) :
    P529.latest p (xs ++ prior) = some v := by
  induction xs with
  | nil => contradiction
  | cons pair rest ih =>
    obtain ⟨k,w⟩ := pair
    by_cases eq : k = p
    · subst k
      have hw := same w (by simp)
      simp [P529.latest,hw]
    · have h : (p,v) ∈ rest := (List.mem_cons.mp hit).resolve_left
        (fun e => eq (Prod.mk.inj e).1.symm)
      simpa only [List.cons_append,P529.latest,ite_eq_right eq] using
        ih h (fun u hu => same u (List.mem_cons_of_mem _ hu))

-- All older bytes may be arbitrary. The schedule itself produces coverage.
theorem newest {c : Call} {b : Buffer} {ops : List Region} (prior : Writes)
    (bounds : Ranges c b) (len : b.words.length ≤ b.capacity)
    (complete : allRegions.all (fun r => ops.contains r) = true)
    {p : P517.Addr} {v : UInt8} (h : (p,v) ∈ P517.init c b) :
    P529.latest p (initialized c b ops ++ prior) = some v := by
  apply lastCopy prior ((covered complete _).mpr h)
  intro u hu
  exact agree (P518.distinct bounds len) ((covered complete _).mp hu) h

structure Run where
  call : Call
  buffer : Buffer
  allocator : Ledger529.Ledger
  request : Session530.Request
  stores : List Region
  previous : Writes

def bytesAt (x : Run) := initialized x.call x.buffer x.stores ++ x.previous

def execute (x : Run) : Option Machine530.State :=
  if allRegions.all (fun r => x.stores.contains r) then
    Session530.check x.allocator x.buffer.base.toNat x.buffer.words.length
      x.buffer.capacity x.request
  else none

theorem unified (initial : Mem 64) (x : Run) (s : Machine530.State)
    (ok : execute x = some s) (bounds : Ranges x.call x.buffer) :
    let b := x.buffer
    let m := install initial (bytesAt x)
    Machine530.run (Session530.history x.request) = some s ∧
    Session530.Linked s x.request ∧
    (∀ i t h, Session530.Command.finish i t h ∈ x.request.beforeUse →
      h = Session530.handle x.allocator b.base.toNat b.words.length b.capacity) ∧
    Session530.Live x.allocator b.base.toNat x.request ∧
    P528.Snapshot m x.call b ∧ P528.Invocation m x.call b := by
  unfold execute at ok
  split at ok
  next complete =>
    obtain ⟨len,run,move,live,link⟩ := Session530.sound ok
    refine ⟨run,link,move,live,?_⟩
    exact P529.fromHistory (xs := bytesAt x) initial bounds len
      (fun h => newest x.previous bounds len complete h)
  · contradiction

#print axioms member
#print axioms covered
#print axioms agree
#print axioms lastCopy
#print axioms newest
#print axioms unified
end Unified530
