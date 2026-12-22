import Tree515

open P515 in
def main : IO Unit := do
  for mode in [:4] do
    let mut tree := P515.Tree.tip
    for i in [:512] do
      let k := match mode with
        | 0 => i + 1
        | 1 => 512 - i
        | 2 => (i * 197) % 512 + 1
        | _ => (i * 53) % 173
      tree := addRow tree (k.toUInt64,i)
      IO.println (String.join ((flat tree).map fun e => toString e.1 ++ toString e.2))
