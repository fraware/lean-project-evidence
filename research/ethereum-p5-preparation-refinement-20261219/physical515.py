"""Extend the generated two-call GDB audit in the disposable checkout."""
from pathlib import Path

path = Path("observe.py")
code = path.read_text()
anchor = "    entry_ctx = read(ctx_ptr, 80)"
ret = '    check(reg("rax") == 1,'
if code.count(anchor) != 1 or code.count(ret) != 1:
    raise RuntimeError("unexpected observer layout")
code = code.replace(anchor, """
    check(mapped(proof_ptr, proof_len), "proof unreadable")
    proof515 = read(proof_ptr, proof_len)
    check(len(proof515) == proof_len, "short proof read")
    for start515, length515 in [(ctx_ptr,80),(work_ptr,work_words*8),(program_ptr,9207808)]:
        check(proof_ptr + proof_len <= start515 or start515 + length515 <= proof_ptr,
              "proof overlaps exclusive range")
    check(read(work_ptr, work_words * 8) == bytes(work_words * 8), "scratch not zeroed")
    entry_ctx = read(ctx_ptr, 80)""")
code = code.replace(ret, """
    check(read(proof_ptr, proof_len) == proof515, "proof changed")
    print("PASS 515 proof bytes", proof_len, "scratch zero words", work_words,
          "proof unchanged on return")
""" + ret)
path.write_text(code)
