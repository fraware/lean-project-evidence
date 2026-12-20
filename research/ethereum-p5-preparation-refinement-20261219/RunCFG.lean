import PrepareCFG

/-- Decimal input lines, one list per line. Reject malformed or oversized words. -/
def main : IO Unit := do
  let input ← IO.getStdin
  repeat
    let line ← input.getLine
    if line.isEmpty then break
    let mut xs : Array UInt64 := #[]
    let fields := line.trimAscii.toString.splitOn " "
    let some fuel := (fields.headD "").toNat? | throw (IO.userError "missing step count")
    for token in fields.drop 1 do
      if token.isEmpty then continue
      let some n := token.toNat? | throw (IO.userError "bad word")
      if n ≥ 2 ^ 64 then throw (IO.userError "word overflow")
      xs := xs.push n.toUInt64
    let .blocks [] out := P57.advance (fuel - 1) (.start xs.toList)
      | throw (IO.userError "unexpected state before return")
    let .done result := P57.tick (.blocks [] out)
      | throw (IO.userError "expected return")
    IO.println (String.intercalate " " (result.map toString))
