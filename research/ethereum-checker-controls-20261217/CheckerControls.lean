import ResearchLinkage

open NativeRustcX64.Sym.FlagResearch

/-- Exercise the exact successful checker on actual mutated ELF files.
The empirical rejection campaign is not a universal checker-soundness theorem. -/
def main (args : List String) : IO Unit := do
  let [dir] := args | throw (IO.userError "expected corpus directory")
  let entries ← (System.FilePath.mk dir).readDir
  let mut count := 0
  let mut positives := 0
  for entry in entries do
    let bytes ← IO.FS.readBinFile entry.path
    match checkLinked bytes with
    | .ok _ =>
      if entry.fileName != "accept.original" then
        throw (IO.userError s!"unexpected acceptance: {entry.fileName}")
      positives := positives + 1
    | .error e =>
      if entry.fileName == "accept.original" then
        throw (IO.userError s!"valid control rejected: {e}")
      let expected :=
        if entry.fileName.startsWith "byte." then some "artifact bytes mismatch"
        else if entry.fileName.startsWith "extent." then some "wrong symbol extent"
        else if entry.fileName.startsWith "permissions." then some "not RX"
        else if entry.fileName.startsWith "architecture." || entry.fileName.startsWith "type." then
          some "wrong ELF type"
        else none
      if let some want := expected then
        if e != want then throw (IO.userError s!"{entry.fileName}: expected {want}, got {e}")
      count := count + 1
  if count != 1331 || positives != 1 then
    throw (IO.userError s!"unexpected counts: {count}, {positives}")
  IO.println s!"PASS: {count} invalid ELF controls rejected; {positives} valid control accepted"
