import Grouping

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
    let groups := (P51.collect xs.toList).toList
    let words := groups.flatMap fun (k, ps) => toString k :: toString ps.length :: ps.map toString
    let sorted := P51.members xs.toList
    let after := sorted.flatMap fun (k, ps) => toString k :: toString ps.length :: ps.map toString
    let first := String.intercalate " " (toString groups.length :: words)
    let second := String.intercalate " " (toString sorted.length :: after)
    IO.println (first ++ "|" ++ second)
