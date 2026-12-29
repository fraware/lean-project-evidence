"""Instrument the P5.32 probe and construct the replay without synthesizing the stack."""
import hashlib
import json
from pathlib import Path
import sys


def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"source drift: {old}")
    return text.replace(old, new)


if sys.argv[1] == "probe":
    path = Path("observe.py")
    src = path.read_text()
    marker = '    Path(f"platform532.{i}.json").write_text'
    # The existing GDB script indents probe532 by four additional spaces.
    src = replace(src, "    " + marker, '''        stack538 = bytes(read(rsp-18768, 18776))
        check(len(stack538) == 18776 and stack538[-8:].hex() == data["retBytes"], "stack snapshot")
        data["stackDigest"] = hashlib.sha256(stack538).hexdigest()
        Path(f"stack538-{i}.raw").write_bytes(stack538)
    ''' + marker)
    path.write_text(src)
elif sys.argv[1] == "replay":
    root = Path(sys.argv[2])
    s = Path("Replay537.lean").read_text()
    s = replace(s, "import Image533", "")
    s = replace(s, "open NativeRustcX64 NativeRustcX64.Image533", "open NativeRustcX64")
    s = replace(s, "  let seed : MachineData", """  let frames ← IO.FS.readBinFile s!"frame-{idx}.raw"
  unless frames.size == 18776 do throw (IO.userError "stack size")
  let baseAddr := regs.rsp.toBitVec - 18768#64
  for j in [:frames.size] do
    mem := mem.insert (baseAddr + BitVec.ofNat 64 j) frames[j]!
  let first := BitVec.ofNat 64 (bias + SLOT_SET)
  let second := BitVec.ofNat 64 (bias + SLOT_COPY)
  for (addr, symbol) in [(first,"memset"), (second,"memcpy")] do
    let value ← IO.FS.readBinFile s!"read-{idx}-{symbol}.bin"
    unless value.size == 8 do throw (IO.userError "slot size")
    for j in [:8] do
      mem := mem.insert (addr + BitVec.ofNat 64 j) value[j]!
  let seed : MachineData""")
    s = replace(s, "build seed (Vector.replicate 18768 0)", "seed")
    layout = json.loads((root / "layout532.json").read_text())
    for name, tag in [("memcpy","SLOT_COPY"),("memset","SLOT_SET")]:
        s = replace(s, tag, str(layout["got"][name]))
    for i in range(2):
        p = json.loads((root/f"platform532.{i}.json").read_text())
        data = (root/f"stack538-{i}.raw").read_bytes()
        if (len(data) != 18776 or p["areas"]["stack"] != [p["rsp"]-18768,18776]
                or hashlib.sha256(data).hexdigest() != p["stackDigest"]
                or data[-8:].hex() != p["retBytes"]):
            raise ValueError("physical stack drift")
        (Path(f"frame-{i}.raw")).write_bytes(data)
    s = replace(s, "  let check := NativeVm.Entry", """  for j in [:frames.size] do
    if st.data.dmem.get? (baseAddr + BitVec.ofNat 64 j) != some frames[j]! then
      throw (IO.userError "stack readback")
  if NativeRustcVmX64.Platform537.stack {st.data with dmem := st.data.dmem.erase baseAddr} 18768 then
    throw (IO.userError "missing first stack byte accepted")
  IO.println s!"PASS 538 physical stack {idx} bytes={frames.size} missing byte rejected"
  let check := NativeVm.Entry""")
    print(s)
else:
    raise ValueError("expected probe or replay")
