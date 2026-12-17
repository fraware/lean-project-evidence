#!/usr/bin/env python3
"""Minimal experimental upstream patch. Fail closed on source drift."""
import sys
from pathlib import Path
p=Path(sys.argv[1])/"formal/Bridge/Elf/Binary/DecodeX64.lean"
old="    -- BT r/m, r (0x0F 0xA3) and BTS r/m, r (0x0F 0xAB)"
new="    -- BT r/m, imm8 (0x0F 0xBA /4) and BTS r/m, imm8 (/5).\n    -- Only canonical register forms at the existing 32/64-bit widths.\n    -- REX.R extends a register operand, not this opcode-extension field.\n    if op2 == 0xBA then\n      if rex.r || rex.x then err \"noncanonical REX for bt/bts immediate\"\n      let m ← decodeModRM opW rex bs pos2\n      let .reg baseReg := m.rm | err \"memory operand in bt/bts immediate unsupported\"\n      if m.regField != 4 && m.regField != 5 then err \"unsupported 0F BA group\"\n      let (imm, next) ← readImmU8 bs m.nextOff\n      if m.regField == 4 then\n        return (.regular .W64 opW (.bt baseReg (.imm (.int64 imm))), next - off)\n      else\n        return (.regular .W64 opW (.bts baseReg (.imm (.int64 imm))), next - off)\n\n    -- BT r/m, r (0x0F 0xA3) and BTS r/m, r (0x0F 0xAB)"
s=p.read_text()
if s.count(old)!=1:
    raise SystemExit("unexpected pinned decoder source")
p.write_text(s.replace(old,new))
