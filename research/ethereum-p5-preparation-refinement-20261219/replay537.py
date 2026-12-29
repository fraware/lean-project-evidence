"""Extend the pinned host replay with the full machine precondition checker."""
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text().replace("Part", "ReplayRange537")
anchor = '    IO.println s!"PASS 534 Host'
if source.count(anchor) != 1:
    raise ValueError("Host replay changed")
print("import Platform537")
print(source.replace(anchor, """    let m := st.data
    let stackSize := NativeRustcVmX64.leanvmVerifyStack
    let areas := NativeRustcVm.Top.entryRegions (NativeRustcVmX64.ctxOf m) args.1 proof.size words.size
    let regions := areas.map (fun r => (r.addr,r.size)) ++ @NativeRustcVmX64.rodataAreas names
    let flip := fun p : BitVec 64 =>
      {m with dmem := m.dmem.insert p ((m.dmem.get? p).getD 0 + 1)}
    unless @NativeRustcVmX64.Platform537.check inst m args.1 proof.data words args.2 do
      throw (IO.userError "full precondition rejected")
    if NativeRustcVmX64.Platform537.stack {m with regs := {m.regs with rsp := 0}} stackSize then
      throw (IO.userError "stack underflow accepted")
    if @NativeRustcVmX64.Platform537.slots inst (flip first) stackSize regions ||
       @NativeRustcVmX64.Platform537.slots inst (flip second) stackSize regions then
      throw (IO.userError "altered GOT accepted")
    if @NativeRustcVmX64.Platform537.constants inst
        (flip (@NativeRustcVmX64.rodataAddr names .zero)) stackSize then
      throw (IO.userError "altered table accepted")
    if @NativeRustcVmX64.Platform537.geometry inst m stackSize [⟨rspOf m,8⟩] then
      throw (IO.userError "return slot overlap accepted")
    IO.println s!"PASS 537 snapshot={idx} stack={stackSize} constants=22 slots=2 controls=5"
"""+anchor))
