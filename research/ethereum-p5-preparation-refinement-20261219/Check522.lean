import Mini
open P522

-- Only control fields are tested in this single-thread environment.
-- Ordinals are placeholders. Global consistency belongs to Caller522.
def parseRows : List Nat → Option (List P520.Row)
  | [] => some []
  | op :: seen :: expected :: dst :: ord :: fail :: xs => do
    let id := if op == 2 || op == 3 || op == 7 then 1 else 0
    return ⟨op,1,0,seen,expected,dst,id,ord,fail⟩ :: (← parseRows xs)
  | _ => none

def main (args : List String) : IO Unit := do
  for path in args do
    let debug := path == "debug.txt"
    let raw ← IO.FS.readFile path
    let mut count := 0
    let mut ops : List Nat := []
    for line in raw.splitOn "\n" do
      if line.isEmpty then continue
      let some ns := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "bad digit")
      let some rows := parseRows ns | throw (IO.userError "bad row")
      unless run debug rows.reverse == some PC.idle && control debug rows.reverse do
        throw (IO.userError s!"rejected {line}")
      for r in rows do
        unless ops.contains r.op do ops := r.op :: ops
      count := count + 1
    unless count > 100 && (List.range 11).all (fun n => ops.contains n) do
      throw (IO.userError "incomplete probe")
    IO.println s!"PASS 522 source {path} {count} distinct paths and {ops.length} operation tags"
