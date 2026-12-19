"""GDB Python file observing a genuine *accepting* aggregate execution proof.

Observes the *original linked* __leanvm_proved_vm_verify, not hosted
native_vm::leanvm_verify. Compares every prepared byte to an independent file.
The output is empirical entry/ABI evidence; it does not prove EntryPre in Lean.
"""
import gdb
import hashlib
import json
import os
from pathlib import Path
import struct

expected_path = Path(os.environ["LPE_EXPECTED_PREPARED"])
out_path = Path(os.environ["LPE_CAPTURE"])
lib_path = Path(os.environ["LPE_LINKED_LIBRARY"])
expected_digest = hashlib.file_digest(expected_path.open("rb"), "sha256").hexdigest()
expected_size = expected_path.stat().st_size
assert expected_size >= 5 * 8 and expected_size % 8 == 0

def check(ok, text):
    if not ok:
        raise RuntimeError("live assembly entry audit: " + text)

def reg(name):
    return int(gdb.parse_and_eval("$" + name)) & ((1 << 64) - 1)

def read(addr, count):
    return bytes(gdb.selected_inferior().read_memory(addr, count))

def mapped(addr, length, need_write=False):
    if length == 0:
        return True
    top = addr + length
    check(top < 1 << 64, "region wraps")
    pid = gdb.selected_inferior().pid
    current = addr
    with open(f"/proc/{pid}/maps", encoding="utf-8") as maps:
        for line in maps:
            start_end, perms, *_ = line.split()
            lo, hi = (int(x, 16) for x in start_end.split("-"))
            if lo <= current < hi and "r" in perms and (not need_write or "w" in perms):
                current = min(hi, top)
            if current == top:
                break
    return current == top

gdb.execute("set pagination off", to_string=True)
gdb.execute("set confirm off", to_string=True)
gdb.execute("set breakpoint pending on", to_string=True)
gdb.execute("set print thread-events off", to_string=True)
bp = gdb.Breakpoint("__leanvm_proved_vm_verify", internal=True)
gdb.execute("run", to_string=True)
check(gdb.selected_thread() is not None, "verifier entry was never reached")
rip = reg("rip")
ctx_ptr = reg("rdi")
rsp = reg("rsp")
check(rsp % 16 == 8 and ctx_ptr != 0 and ctx_ptr % 8 == 0, "SysV stack/context alignment")
check(mapped(ctx_ptr, 80), "context unreadable")
ctx = list(struct.unpack("<10Q", read(ctx_ptr, 80)))
proof_ptr, proof_len, program_ptr, program_len = ctx[:4]
work_ptr, work_words = ctx[8:10]
check(proof_len > 0, "positive execution proof unexpectedly empty")
check(program_len * 8 == expected_size, "cached program length differs from canonical preparation")
check(program_ptr != 0 and program_ptr % 8 == 0, "unaligned program pointer")
check(work_ptr != 0 and work_ptr % 8 == 0 and work_words == 100196, "invalid work buffer")
check(mapped(program_ptr, program_len * 8), "program bytes unreadable")
check(mapped(work_ptr, work_words * 8, True), "work buffer not writable")
check(proof_ptr + proof_len < 1 << 64, "proof region wraps")
check(ctx_ptr + 80 < 1 << 64, "context region wraps")

regions = {
    "context": (ctx_ptr, 80),
    "program": (program_ptr, program_len * 8),
    "work": (work_ptr, work_words * 8),
}
ranges = sorted((base, base + length, name) for name, (base, length) in regions.items())
for (_, end, name), (start, _, next_name) in zip(ranges, ranges[1:]):
    check(end <= start, f"overlap of {name} and {next_name}")

entry_ctx = read(ctx_ptr, 80)
entry_bytes = read(program_ptr, program_len * 8)
entry_hash = hashlib.sha256(entry_bytes).hexdigest()
check(entry_hash == expected_digest, "ACTUAL PREPARED PROGRAM DOES NOT MATCH canonical guest")
check(entry_bytes == expected_path.read_bytes(), "full byte-for-byte program mismatch")
return_addr = struct.unpack("<Q", read(rsp, 8))[0]
saved_regs = {name: reg(name) for name in ("rbx", "rbp", "r12", "r13", "r14", "r15")}
initial_df = reg("eflags") & (1 << 10)
thread = gdb.selected_thread().global_num
bp.delete()
ret_bp = gdb.Breakpoint(f"*{return_addr:#x}", internal=True)
ret_bp.thread = thread
gdb.execute("continue", to_string=True)
check(gdb.selected_thread() is not None, "linked verifier did not return")
check(reg("rip") == return_addr and reg("rsp") == rsp + 8, "return pc/stack contract violated")
check(reg("rax") == 1, "the valid aggregate execution proof was rejected")
check(all(reg(name) == value for name, value in saved_regs.items()), "SysV callee-saved register corrupted")
check((reg("eflags") & (1 << 10)) == initial_df, "direction flag changed")
check(read(ctx_ptr, 80) == entry_ctx, "verifier modified input context")
check(hashlib.sha256(read(program_ptr, program_len * 8)).hexdigest() == entry_hash,
      "verifier modified prepared program")
ret_bp.delete()
result = {
    "status": "empirically_confirmed_under_one_linked_execution",
    "assembly_entry_reached": True,
    "assembly_symbol": "__leanvm_proved_vm_verify",
    "entry_pc": rip,
    "entry_rsp": rsp,
    "return_pc": return_addr,
    "context_address": ctx_ptr,
    "context_words": ctx,
    "entry_program_sha256": entry_hash,
    "expected_program_sha256": expected_digest,
    "entry_program_bytes": expected_size,
    "work_words": work_words,
    "verdict": 1,
    "callee_saved_preserved": True,
    "direction_flag_preserved": True,
    "input_buffers_unchanged": True,
    "linked_library_sha256": hashlib.file_digest(lib_path.open("rb"), "sha256").hexdigest(),
    "limitations": [
        "one successful execution proof, not a universal correctness guarantee",
        "GDB and SHA256 equality checks are empirical and external to Lean kernel",
        "no ISA symbolic-execution proof or all-input EntryPre guarantee",
        "no LLVM/linker/ELF structural checker run in this job",
    ],
}
out_path.parent.mkdir(parents=True, exist_ok=True)
out_path.write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
print("PASS POSITIVE LINKED VM ENTRY: valid execution proof accepted; complete program buffer and tested ABI unchanged")
gdb.execute("continue", to_string=True)
check(gdb.selected_inferior().pid == 0, "caller did not exit")
