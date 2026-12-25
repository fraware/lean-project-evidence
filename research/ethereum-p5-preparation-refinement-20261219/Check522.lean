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

open P522.PC

def states (debug : Bool) : List PC :=
  [idle,fast,force,enter,PC.compare 1,PC.compare 2,PC.compare 3,park,blocked,
   reload,owner,filled,wake false,wake true,ready] ++ (if debug then [checked] else [])

def domain : List P520.Row := Id.run do
  let mut rows : List P520.Row := []
  for rule in rules520 do
    let [op,x,dst,ord,fail] := rule | continue
    for v in (if op == 1 then [0,1,2,3,5] else [x]) do
      let expected := if op == 1 || op == 2 then x else 0
      let id := if op == 2 || op == 3 || op == 7 then 1 else 0
      rows := ⟨op,1,0,v,expected,dst,id,ord,fail⟩ :: rows
  for op in [4,5,6,8,9,10] do
    rows := ⟨op,1,0,0,0,0,0,0,0⟩ :: rows
  return rows

abbrev Edge := PC × P520.Row × PC

def matrix (debug : Bool) : List Edge := Id.run do
  let mut enabled : List Edge := []
  for pc in states debug do
    for r in domain do
      -- Independent get() calls after an error are outside this
      -- one-call experiment. Retry traces test those separately.
      if pc == idle && r.op == 0 then continue
      if wellFormed r then
        if let some out := next debug pc r then
          enabled := (pc,r,out) :: enabled
  return enabled

def main (args : List String) : IO Unit := do
  for path in args do
    let debug := path == "debug.txt"
    let raw ← IO.FS.readFile path
    let mut observed : List Edge := []
    let mut count := 0
    let mut ops : List Nat := []
    for line in raw.splitOn "\n" do
      if line.isEmpty then continue
      let some ns := (line.splitOn " ").mapM String.toNat? | throw (IO.userError "bad digit")
      let some rows := parseRows ns | throw (IO.userError "bad row")
      unless run debug rows.reverse == some PC.idle && control debug rows.reverse do
        throw (IO.userError s!"rejected {line}")
      let mut pc := PC.idle
      for r in rows do
        let some out := next debug pc r | throw (IO.userError "step")
        let edge := (pc,r,out)
        unless observed.contains edge do observed := edge :: observed
        unless (states debug).contains out do throw (IO.userError "state outside domain")
        pc := out
        unless ops.contains r.op do ops := r.op :: ops
      count := count + 1
    unless count > 100 && (List.range 11).all (fun n => ops.contains n) do
      throw (IO.userError "incomplete probe")
    let enabled := matrix debug
    let extra := enabled.filter fun x => !observed.contains x
    let missed := observed.filter fun x => !enabled.contains x
    IO.println s!"matrix {path} states={(states debug).length} alphabet={domain.length} allowed={enabled.length} observed={observed.length} extra={extra.length} missed={missed.length}"
    unless extra.isEmpty && missed.isEmpty do
      for (pc, r, _) in extra do
        IO.println s!"extra {(states debug).idxOf pc} {r.op} {r.seen} {r.expected} {r.dst}"
      throw (IO.userError "edge mismatch")
    IO.println s!"PASS 522 source {path} {count} distinct paths and {ops.length} operation tags"
