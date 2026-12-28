"""Generate fixed x64 state inputs from the two accepting P5.32 entries."""
import hashlib
import json
from pathlib import Path
import struct
import sys

root = Path(sys.argv[1])
elf = (root / "observed529.so").read_bytes()
layout = json.loads((root / "layout532.json").read_text())
print("""import Image533
import Host534
open NativeRustcX64.BinaryBridge VmAsm.Statement.BinaryX64
open NativeRustcX64 NativeRustcX64.Image533
abbrev Part := Nat × String
""")
seen = []
for i in range(2):
    def record(stem):
        return json.loads((root / f"{stem}.{i}.json").read_text())

    p = record("platform532")
    hit = record("once")["end"]
    entry = record("entry")
    if (p["pid"],p["thread"],p["pc"]) != (hit["pid"],hit["thread"],hit["pc"]):
        raise ValueError("execution identity")
    if p["pc"] != p["bias"] + layout["entry"] or entry["verdict"] != 1:
        raise ValueError("entry point or verdict")
    if p["sha256"] != hashlib.sha256(elf).hexdigest():
        raise ValueError("ELF drift")
    if hit["regs"]["rdi"] != p["rdi"] or hit["regs"]["rsp"] != p["rsp"] or p["df"]:
        raise ValueError("initial registers")
    if p["words"] != entry["context_words"] or p["words"][2:4] != hit["words"][1:3]:
        raise ValueError("cache mismatch")
    if struct.pack("<10Q",*p["words"]) != (root / f"ctx.{i}.bin").read_bytes():
        raise ValueError("context mismatch")
    seen.append((p["pid"],p["thread"],hit["address"],p["words"][2]))
    regs = ", ".join(f"{r} := {v}" for r,v in hit["regs"].items())
    print(f"def bias{i} : Nat := {p['bias']}")
    print(f"def regs{i} : Reg64s := {{ {regs} }}")
    print(f"def pc{i} : Int64 := {p['pc']}")
    a,l,b,m,*pub,c,n = p["words"]
    print(f"def args{i} : NativeVm.Entry.Areas × Vector UInt64 4 := (⟨{a},{b},{c},{n}⟩,#v{pub})")
    parts = []
    def add(address, name, data):
        file = f"input-{i}-{name}.bin"
        Path(file).write_bytes(data)
        parts.append((address,address+len(data),file))

    for name in ("ctx","proof","program","work"):
        addr,n = p["areas"]["context" if name == "ctx" else name]
        data = (root / f"{name}.{i}.bin").read_bytes()
        if len(data) != n:
            raise ValueError(name)
        add(addr,name,data)
    add(hit["address"],"cache",struct.pack("<4Q",*hit["words"]))
    va,off,n = layout["sections"][".rodata"]
    ro = elf[off:off+n]
    if hashlib.sha256(ro).hexdigest() != p["sections"][".rodata"] or len(layout["tables"]) != 22:
        raise ValueError("table source")
    for j,(_,addr,size) in enumerate(layout["tables"]):
        if not va <= addr < addr+size <= va+n:
            raise ValueError("table extent")
        add(p["bias"]+addr,f"table{j}",ro[addr-va:addr-va+size])
    limits = sorted([(a,b) for a,b,_ in parts] + [(a,a+n) for name,(a,n) in p["areas"].items()
                      if name in ("stack","memcpy","memset")])
    if not all(0<a<b<2**64 for a,b in limits) or any(x[1]>y[0] for x,y in zip(limits,limits[1:])):
        raise ValueError("region overlap")
    print(f"def parts{i} : List Part := [" + ",\n".join(f'({a},"{f}")' for a,b,f in parts) + "]")
    checks = []
    for name,addr,data in [("ret",p["rsp"],p["retBytes"])] + [
        (k,p["areas"][k][0],p["gotBytes"][k]) for k in ("memcpy","memset")]:
        fn = f"read-{i}-{name}.bin"
        Path(fn).write_bytes(bytes.fromhex(data))
        checks.append(f'({addr},"{fn}")')
    print(f"def check{i} : List Part := parts{i} ++ [" + ",".join(checks) + "]")
if seen[0][0] != seen[1][0] or seen[0][1] == seen[1][1] or seen[0][2:] != seen[1][2:]:
    raise ValueError("cross-entry mismatch")

print("""
def replay (layout : X64ElfLayout) (bias : Nat) (args : NativeVm.Entry.Areas × Vector UInt64 4) (idx : Nat) (regs : Reg64s) (pc : Int64) (parts checks : List Part) : IO Unit := do
  let mut mem : DataMem := ∅
  for (addr,file) in parts do
    let bytes ← IO.FS.readBinFile file
    for j in [:bytes.size] do
      mem := mem.insert (BitVec.ofNat 64 (addr+j)) bytes[j]!
  let seed : MachineData := {regs := regs, dmem := mem}
  let st : MachineState := ⟨build seed (Vector.replicate 18768 0),pc⟩
  if st.data.regs != regs || st.data.df || st.pc != pc then
    throw (IO.userError "register mismatch")
  let proof ← IO.FS.readBinFile s!"input-{idx}-proof.bin"
  let prog ← IO.FS.readBinFile s!"input-{idx}-program.bin"
  if prog.size % 8 != 0 then throw (IO.userError "unaligned length")
  let mut words : Array UInt64 := #[]
  for i in [:prog.size / 8] do
    let mut x : UInt64 := 0
    for j in [:8] do
      x := x * 256 + prog[8*i+7-j]!.toUInt64
    words := words.push x
  let shifted := Host534.relocate layout bias
  if h : shifted.structuralOk vmX64ElfSpec = true then
    let inst := Host534.readyHost shifted h
    let names := @instLabelsOfHost inst
    unless (@Labels.label names "leanvm_verify") == st.pc &&
        (@Labels.label names "memcpy") == Int64.ofNat (bias+0x246c80) &&
        (@Labels.label names "memset") == Int64.ofNat (bias+0x246ce0) &&
        (@Labels.gotSlot names "memcpy") == Int64.ofBitVec second &&
        (@Labels.gotSlot names "memset") == Int64.ofBitVec first do
      throw (IO.userError "runtime label or GOT mismatch")
    IO.println s!"PASS 534 Host pc={st.pc} functions={layout.codeAddrs.length} tables={layout.rodataAddrs.length}"
  else throw (IO.userError "relocated structural check")
  let check := NativeVm.Entry.Check534.check st.data.dmem (UInt64.ofBitVec regs.rdi.toBitVec) args.1
  unless check proof.data words args.2 do throw (IO.userError "EntryPre")
  if check proof.data (words.set! 0 (words[0]! + 1)) args.2 ||
      check (proof.data.set! 0 (proof.data[0]! + 1)) words args.2 ||
      check proof.data words (args.2.set 0 (args.2[0] + 1)) then
    throw (IO.userError "accepted mutation")
  IO.println s!"PASS 534 EntryPre proof={proof.size} words={words.size} controls=3"
  let mut count := 0
  for (addr,file) in checks do
    let bytes ← IO.FS.readBinFile file
    for j in [:bytes.size] do
      if st.data.dmem.get? (BitVec.ofNat 64 (addr+j)) != some bytes[j]! then
        throw (IO.userError s!"mismatch {file} {j}")
    count := count + bytes.size
  IO.println s!"PASS 533 Kraken data state pc={pc} ranges={checks.length} bytes={count}"

def main : IO Unit := do
  let elf ← IO.FS.readBinFile "observed529.so"
  match checkLinkedElfX64 vmX64ElfSpec elf [] with
  | .error msg =>
    if !msg.contains "GOT slot" then throw (IO.userError msg)
    IO.println s!"PASS 534 unhinted rejection {msg}"
  | .ok _ => throw (IO.userError "unexpected unhinted success")
  let layout ← match checkLinkedElfX64 vmX64ElfSpec elf Host534.hints with
    | .error msg => throw (IO.userError msg)
    | .ok l => pure l
  replay layout bias0 args0 0 regs0 pc0 parts0 check0
  replay layout bias1 args1 1 regs1 pc1 parts1 check1
""")
