import Sources531
import Lease531
import Plan530

namespace Joined531
open Session530 Sources531 Plan530
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192
deriving instance DecidableEq for Machine530.Primitive

-- Frozen projection of 52262925487. This is a witness for one run.
def words : List UInt64 := [2685702913610360580, 2554289304181433043, 17655812207902629820, 17578795696007845750, 19, 14, 1, 1, 10, 2, 1, 4, 3, 1, 2, 4, 1, 7, 5, 1, 6, 6, 1, 9, 7, 1, 5, 8, 1, 8, 10, 1, 12, 11, 1, 11, 12, 1, 13, 13, 1, 14, 18446744073709551615, 1, 18, 9, 5, 4503664052076544, 17]
def key : Lease531.Key := ⟨2,94804831275360,512⟩
def lifetime : List Lease531.Event := [0,3,1,2,4,5].map (key, ·)
def left : List Obs := [⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,
  ⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 0⟩]
def right : List Obs := [⟨2,0,.load⟩]

-- Omit other generations. The audit ID is one-based.
def ledger : Ledger529.Ledger := { initial with next := key.ticket - 1 }
def plan : Plan :=
  ⟨[.inl (1,1,.load 0),.inl (2,1,.load 0),.inl (3,1,.load 0),
    .inl (4,1,.cas 3 1 true 0)],1,5,[],2,6,5,[]⟩
def payload := handle ledger key.base words.length (key.size / 8)
def req := request plan payload

theorem uniqueHistory : reconstruct left right = [history req] := by decide +kernel

theorem witnessed :
    Lease531.run .absent lifetime = some .freed ∧
    payload.ticket + 1 = key.ticket ∧ payload.base = key.base ∧
    payload.capacity * 8 = key.size ∧ payload.size = 49 ∧
    ∃ z, Machine530.run (history req) = some z ∧ Transfer plan z ∧
      Live ledger key.base req ∧ Visibility528.Execution (graph z) := by
  refine ⟨by decide +kernel,rfl,rfl,rfl,rfl,?_⟩
  have ok : (Session530.check ledger key.base words.length (key.size / 8) req).isSome =
      true := by decide +kernel
  obtain ⟨z,hz⟩ := Option.isSome_iff_exists.mp ok
  obtain ⟨_,runOK,_,live,_⟩ := Session530.sound hz
  exact ⟨z,runOK,Plan530.bound plan hz,live,Machine530.projection z⟩

#print axioms uniqueHistory
#print axioms witnessed
end Joined531
