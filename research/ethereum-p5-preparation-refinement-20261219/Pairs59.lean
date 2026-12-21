import Contract59

def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let [a,b] := line.trimAscii.toString.splitOn " " | throw (IO.userError "expected two words")
    let some x := a.toNat? | throw (IO.userError "invalid first word")
    let some y := b.toNat? | throw (IO.userError "invalid second word")
    if x ≥ 2^64 || y ≥ 2^64 then throw (IO.userError "word overflow")
    IO.println (String.intercalate " " ((P59.payload x.toUInt64 y.toUInt64).map toString))
