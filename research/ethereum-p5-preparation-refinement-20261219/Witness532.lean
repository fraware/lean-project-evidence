import Observation532
import Joined531
namespace Witness532
open Observation532 Coherence532 Sources531
set_option maxHeartbeats 3000000
set_option maxRecDepth 8192

-- The observer in this specific experiment was spawned after the release.
-- We include that additional order here, not in the general projection.
def ids : List Nat := [1,2,3,4,5,6]
def log (i : Nat) : Obs :=
  if i ≤ 3 then ⟨1,3,.load⟩ else if i = 4 then ⟨1,3,.cas 3 1 true⟩
  else if i = 5 then ⟨1,1,.swap 0⟩ else ⟨2,0,.load⟩

def sample : Input :=
  ⟨ids,log,fun i => if i = 5 then some 4 else if i = 6 then some 5 else none,
   [4,5],fun i j => i ∈ ids ∧ j ∈ ids ∧ i < j⟩

theorem frozen :
    ids.map log = Joined531.left ++ Joined531.right ∧
    reconstruct Joined531.left Joined531.right = [Session530.history Joined531.req] :=
  ⟨rfl,Joined531.uniqueHistory⟩

theorem lawful : Laws sample := by
  constructor
  · decide +kernel
  · decide +kernel
  · intro i
    simp [sample,ids,log,changes]
    <;> grind [changes]
  · intro i hi w hw
    simp [sample,ids] at hi hw ⊢
    grind
  · simp [sample,ids,log,output]
  · simp [sample,ids,log,changes,pos,index,model]
  · simp [sample,ids,log,allowed]
  · exact fun _ a _ b _ lt => ⟨a,b,lt⟩
  · have all : ∀ i ∈ ids, ∀ j ∈ ids, i < j →
        pos sample (sample.fromId i) ≤ pos sample (sample.fromId j) := by decide +kernel
    exact fun i j h => all i h.1 j h.2.1 h.2.2
  · have all : ∀ i ∈ ids, ∀ j ∈ ids, i < j → changes (log i).kind = true →
        pos sample (some i) ≤ pos sample (sample.fromId j) := by decide +kernel
    exact fun i j h => all i h.1 j h.2.1 h.2.2

theorem actualSource :
    P521.rf (event (model sample) (occurrence sample 5))
      (event (model sample) (occurrence sample 6)) := by
  apply (exactRF (permitted lawful) (List.mem_map.mpr ⟨5,by decide,rfl⟩)
    (List.mem_map.mpr ⟨6,by decide,rfl⟩)).mpr
  exact ⟨rfl,rfl⟩

theorem wrongSource :
    ¬ Laws {sample with fromId := fun i => if i = 6 then some 4 else sample.fromId i} := by
  intro h
  have bad := h.observed 6 (by decide)
  exact (by decide : (0 : Nat) ≠ 1) bad

theorem reversed : ¬ Laws {sample with mo := [5,4]} := by
  intro h
  have bad := h.rmw 4 (by decide) rfl
  exact (by decide : (some 5 : Option Nat) ≠ some 4) bad

#print axioms frozen
#print axioms lawful
#print axioms actualSource
#print axioms wrongSource
#print axioms reversed
end Witness532
