import Bridge.NativeVm.Model.Program.Prepare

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
    IO.println (String.intercalate " " ((NativeVm.Model.prepare xs.toList).map toString))
