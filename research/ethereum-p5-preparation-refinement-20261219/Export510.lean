import Composition510

def main : IO Unit := do
  IO.println "const ROWS: [&[u64]; 6] = ["
  for row in P510.rows do
    IO.println ("    &[" ++ String.intercalate ", " (row.map toString) ++ "],")
  IO.println "];"
