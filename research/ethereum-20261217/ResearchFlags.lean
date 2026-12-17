import LeanVM.Arithmetization.Bytecode

open LeanVM.Parameters LeanVM.Semantics LeanVM.Arithmetization

-- Executable diagnostic on the actual upstream Lean decoder, independent of proof candidates.
-- The output is compared with the native Rust result and a separate expected fixture.
#eval show IO Unit from do
  let accepted := (List.range 8192).filter fun n ↦ (keccakFlags? (K.ofBits n)).isSome
  let rejected := accepted.flatMap fun w ↦
    (List.range 51).map fun i ↦ (keccakFlags? (K.ofBits (w + 2 ^ (13 + i)))).isNone
  unless rejected.all id do
    throw (IO.userError "high-bit flag accepted")
  IO.println ("RESEARCH_FLAGS=" ++ String.intercalate "," (accepted.map toString))
  IO.println ("RESEARCH_HIGH_REJECTED=" ++ toString rejected.length)
