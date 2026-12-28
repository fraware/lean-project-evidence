import Owner533
open Owner533
open Sources531
def cases531 : List (List Obs × List Obs) := [
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩,⟨1,0,.load⟩],[⟨2,0,.load⟩,⟨2,0,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩,⟨1,0,.load⟩],[⟨2,1,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩,⟨1,0,.load⟩],[⟨2,2,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩,⟨1,0,.load⟩],[⟨2,3,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩],[⟨2,0,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩],[⟨2,1,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩],[⟨2,2,.load⟩]),
([⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.load⟩,⟨1,3,.cas 3 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 2⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.load⟩,⟨1,2,.cas 2 1 true⟩,⟨1,1,.swap 0⟩],[⟨2,3,.load⟩])
]
def main : IO Unit := do
  for (left,right) in cases531 do
    let a := (candidates left right).map signature
    let b := (reconstruct left right).map legacy
    if a.isEmpty || a.length != b.length || a.eraseDups.length != a.length ||
        b.eraseDups.length != b.length || !a.all (fun x => b.contains x) then
      throw (IO.userError s!"mismatch {a.length} versus {b.length}")
    IO.println s!"PASS 533 exact interleaving and occurrence signatures {a.length}"
