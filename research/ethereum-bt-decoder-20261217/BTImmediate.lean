import Bridge.Elf.Binary.DecodeX64

open NativeRustc.Binary.X64

namespace BTImmediateResearch

def bytes (xs : List Nat) : ByteArray := ⟨(xs.map UInt8.ofNat).toArray⟩

def encode (wide : Bool) (reg group imm : Nat) : ByteArray :=
  let rexPrefix := if wide || reg ≥ 8 then [0x40 + (if wide then 8 else 0) + (if reg ≥ 8 then 1 else 0)] else []
  bytes (rexPrefix ++ [0x0f, 0xba, 0xc0 + group*8 + reg%8, imm])

def expected (wide : Bool) (reg group imm : Nat) : Option (Instr × Nat) := do
  let w := if wide then Width.W64 else Width.W32
  let dst ← decodeReg w true reg
  let n := if wide || reg ≥ 8 then 5 else 4
  let op := if group == 4 then Operation.bt dst (.imm (.int64 (Int64.ofNat imm)))
    else Operation.bts dst (.imm (.int64 (Int64.ofNat imm)))
  return (.regular .W64 w op, n)

def good (wide : Bool) (reg group imm : Nat) : Bool :=
  (decodeX64Instr (encode wide reg group imm) 0 4096).toOption == expected wide reg group imm

theorem artifact_bt :
    (decodeX64Instr (bytes [0x0f,0xba,0xe7,4]) 0 4096).toOption =
      some (.regular .W64 .W32 (.bt (.low .rdi .W32) (.imm (.int64 4))),4) := by decide +kernel

theorem high_bts :
    (decodeX64Instr (bytes [0x49,0x0f,0xba,0xef,255]) 0 4096).toOption =
      some (.regular .W64 .W64 (.bts (.low .r15 .W64) (.imm (.int64 255))),5) := by decide +kernel

def invalid : List (List Nat) :=
  [[],[0x0f],[0x0f,0xba],[0x0f,0xba,0xe7],
   [0x49,0x0f,0xba,0xef],[0x0f,0xba,0x20,4],
   [0x0f,0xba,0x28,4],[0x44,0x0f,0xba,0xe7,4],
   [0x42,0x0f,0xba,0xe7,4],[0x66,0x0f,0xba,0xe7,4],
   [0xf3,0x0f,0xba,0xe7,4],
   [0x0f,0xba,0xc0,4],[0x0f,0xba,0xc8,4],
   [0x0f,0xba,0xd0,4],[0x0f,0xba,0xd8,4],
   [0x0f,0xba,0xf0,4],[0x0f,0xba,0xf8,4]]

theorem rejected_controls :
    invalid.all (fun xs => (decodeX64Instr (bytes xs) 0 4096).toOption.isNone) = true := by
  decide +kernel

end BTImmediateResearch

open BTImmediateResearch

def main : IO Unit := do
  let mut count := 0
  for wide in [false,true] do
    for reg in List.range 16 do
      for group in [4,5] do
        for imm in List.range 256 do
          unless good wide reg group imm do
            throw (IO.userError s!"decode mismatch: {wide} {reg} {group} {imm}")
          count := count + 1
  if count != 16384 then throw (IO.userError "wrong test count")
  IO.println s!"PASS: {count} canonical register encodings, {invalid.length} rejection controls"

#print axioms BTImmediateResearch.artifact_bt
#print axioms BTImmediateResearch.high_bts
#print axioms BTImmediateResearch.rejected_controls
