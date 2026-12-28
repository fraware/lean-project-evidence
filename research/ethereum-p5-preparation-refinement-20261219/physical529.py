"""GDB-only extension. Run after physical528.py on the disposable x86 build."""
from pathlib import Path
from observe510 import edit

caller = Path("upstream/bindings/rust/src/aggregate.rs")
at = "    let warm = PREPARED.get().is_some();"
edit(caller, at, "    proved_vm::marker529(&PREPARED);\n" + at)
vm = Path("upstream/bindings/proved_vm/src/lib.rs")
anchor = "pub fn trace528("
edit(vm, anchor, """
pub fn marker529<T>(cell: &T) {
    // This disposable image must run under the supplied debugger.
    // Present the actual static cell before any initialization or fast path.
    unsafe {
        core::arch::asm!("int3", in("rdi") std::ptr::from_ref(cell),
                         in("rsi") std::mem::size_of_val(cell),
                         in("rdx") 0x529a11u64, options(nostack));
    }
}
""" + anchor)

observer = Path("observe.py")
run = '    gdb.execute("run" if i == 0 else "continue", to_string=True)'
edit(observer, run, run + '''
    from pathlib import Path
    check(reg("rdx") == 0x529a11, "missing static marker")
    static529 = reg("rdi")
    check(reg("rsi") == 32 and static529 % 8 == 0, "unexpected OnceLock layout")
    def snapshot529():
        return list(struct.unpack("<4Q", read(static529, 32)))
    def event529():
        pc = reg("rip")
        return dict(pid=gdb.selected_inferior().pid, thread=gdb.selected_thread().global_num,
                    pc=pc, prior=bytes(read(pc-15,15)).hex(), address=static529,
                    words=snapshot529(), regs={r:reg(r) for r in
                        "rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15".split()})
    start529 = event529()
    hits529 = []
    class Access529(gdb.Breakpoint):
        def __init__(self, index):
            self.index529 = index
            super().__init__(f"*(unsigned long long *){static529+8*index:#x}",
                             gdb.BP_WATCHPOINT, wp_class=gdb.WP_ACCESS, internal=True)
        def stop(self):
            hit = event529()
            hit["index"] = self.index529
            hits529.append(hit)
            print("WATCH529", i, self.index529, hit["pc"], *hit["words"], flush=True)
            return False
    watch529 = [Access529(j) for j in range(4)]
    gdb.execute("continue", to_string=True)
    for probe529 in watch529:
        probe529.delete()
    end529 = event529()
    Path(f"once.{i}.json").write_text(json.dumps(dict(start=start529, hits=hits529,
        end=end529), indent=2))
    check(hits529 and end529["thread"] == start529["thread"], "empty or migrated")
    check(reg("rip") != start529["pc"], "unexpected repeated trap")
''')
