import Tree515
open P515

-- Preorder page arities. Sibling spine cells contribute children only.
def arities (start : Bool) : P515.Tree → List Nat
  | .tip => []
  | .edge c => (if start then [0] else []) ++ arities true c
  | .slot c _ t =>
    (if start then [width t + 1] else []) ++ arities true c ++ arities false t

def main : IO Unit := do
  for mode in [:3] do
    let mut tree := P515.Tree.tip
    for i in [:2048] do
      let k := match mode with
        | 0 => i % 1024
        | 1 => 1023 - i % 1024
        | _ => (i * 397) % 1024
      tree := addRow tree ((k+1).toUInt64,i)
      IO.println (String.join ((arities true tree).map fun n => toString n ++ ","))
