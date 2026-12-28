import Session530
namespace Replay530
open Session530 Translate529
set_option maxHeartbeats 8000000
set_option maxRecDepth 8192
def observed : List Command := [.atomic 1 5 (.load 0),
  .atomic 2 5 (.load 0),
  .atomic 3 5 (.load 0),
  .atomic 4 5 (.load 0),
  .atomic 5 5 (.cas 3 1 true 0),
  .finish 8 5 ⟨0,140737182171136,1021460,1150976⟩,
  .atomic 9 5 (.load 8),
  .atomic 26 6 (.load 8),
  .atomic 27 6 (.load 8),
  .atomic 28 6 (.load 8)]
def expected : List Action := [⟨1,5,0,.load⟩,
  ⟨2,5,0,.load⟩,
  ⟨3,5,0,.load⟩,
  ⟨4,5,0,.load⟩,
  ⟨5,5,0,.claim⟩,
  ⟨8,5,1,.publish⟩,
  ⟨9,5,2,.load⟩,
  ⟨26,6,2,.load⟩,
  ⟨27,6,2,.load⟩,
  ⟨28,6,2,.load⟩]

def request : Request := ⟨observed.take 8,6,27,8,[]⟩
def select (r : Request) := Session530.check initial 140737182171136 1021460 1150976 r

theorem rows :
    (Machine530.run (observed.filterMap atom)).map (fun s => s.rows.reverse) =
    some expected := by decide +kernel

theorem accepted : (select request).isSome = true := by decide +kernel

theorem linked : ∃ s, select request = some s ∧ Linked s request ∧
    Live initial 140737182171136 request := by
  obtain ⟨s,h⟩ := Option.isSome_iff_exists.mp accepted
  have res := Session530.sound h
  exact ⟨s,h,res.2.2.2.2,res.2.2.2.1⟩

theorem controls :
    (select {request with fromId := 5}).isSome = false ∧
    (select {request with throughReturn := [.clear 0]}).isSome = false ∧
    (select {request with beforeUse := request.beforeUse.set 5
      (.finish 8 5 ⟨1,140737182171136,1021460,1150976⟩)}).isSome = false := by decide +kernel

#print axioms rows
#print axioms accepted
#print axioms linked
#print axioms controls
end Replay530
