import Checker511

def words (line : String) : IO (List UInt64) := do
  let mut result := #[]
  for s in line.trimAscii.toString.splitOn " " do
    let some n := s.toNat? | throw (IO.userError "bad word")
    if n ≥ 2^64 then throw (IO.userError "word overflow")
    result := result.push n.toUInt64
  return result.toList

def readRows (h : IO.FS.Stream) : IO (List P52.Entry) := do
  let some count := (← h.getLine).trimAscii.toString.toNat? | throw (IO.userError "missing count")
  if count > 8192 then throw (IO.userError "too many groups")
  let mut result := #[]
  for _ in [:count] do
    let k :: ps ← words (← h.getLine) | throw (IO.userError "missing group")
    result := result.push (k, ps)
  return result.toList

def main : IO Unit := do
  let h ← IO.getStdin
  for i in [:1024] do
    let xs ← words (← h.getLine)
    let raw ← readRows h
    let sorted ← readRows h
    unless xs.length == 8192 && P511.check xs raw sorted do
      throw (IO.userError s!"collection mismatch at {i}")
    if i % 128 == 0 then IO.println s!"checked block {i}"
  unless (← h.getLine).isEmpty do throw (IO.userError "trailing data")
  IO.println "PASS executable Lean validator on 1024 observed blocks"
