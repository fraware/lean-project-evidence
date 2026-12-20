import IV

/-- Decimal input lines, one list per line. Reject malformed or oversized words. -/
def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let mut xs : Array UInt64 := #[]
    for token in line.trimAscii.toString.splitOn " " do
      if token.isEmpty then continue
      let some n := token.toNat? | throw (IO.userError "bad word")
      if n ≥ 2 ^ 64 then throw (IO.userError "word overflow")
      xs := xs.push n.toUInt64
    let prepared := P54.prepared xs.toList
    unless prepared == NativeVm.Model.prepare xs.toList do
      throw (IO.userError "model mismatch")
    let ws := (List.range (xs.size + 2)).map (P54.ivWord xs.toList)
    IO.println (String.intercalate " " (ws.map toString) ++ "|" ++
      String.intercalate " " (prepared.map toString))
