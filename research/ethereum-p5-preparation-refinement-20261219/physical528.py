"""Extend the disposable P518 checkout, leaving upstream sources untouched."""
from pathlib import Path
from observe510 import edit

root = Path("upstream/bindings")
vm = root / "proved_vm/src/lib.rs"
anchor = "fn generation512(v: &Vec<u64>) -> usize {"
edit(vm, anchor, """
pub fn trace528(stage: &str, prepared: &Prepared) {
    let v = &prepared.0;
    eprintln!("EVENT528 {} {} {} {} {} {} {}", stage, std::process::id(),
        generation512(v), v.as_ptr().addr(), v.len(), v.capacity(),
        std::ptr::from_ref(prepared).addr());
}
""" + anchor)
for stage in ("enter", "leave"):
    marker = f'    eprintln!("TRACE512 {stage}'
    edit(vm, marker, f'    trace528("{stage}", prepared);\n' + marker)
edit(root / "rust/src/aggregate.rs",
     "    let value = PREPARED.get_or_init(|| proved_vm::prepare(canonical));", """
    let value = PREPARED.get_or_init(|| {
        let v = proved_vm::prepare(canonical);
        proved_vm::trace528("callback", &v);
        v
    });
    let slot = PREPARED.get().expect("completed");
    assert!(std::ptr::eq(slot, value));
    proved_vm::trace528(if warm { "warm" } else { "cold" }, slot);""")

obs = Path("observe.py")
anchor = "    ret_bp.thread = thread"
edit(obs, anchor, anchor + '''
    import sys
    for name528, data528 in [
        ("ctx", entry_ctx), ("proof", proof515), ("program", entry_bytes),
        ("work", read(work_ptr, work_words * 8)),
        ("source_ctx", (root518 / "ctx518.bin").read_bytes()),
        ("source_proof", (root518 / "proof518.bin").read_bytes())
    ]:
        (root518 / f"{name528}.{i}.bin").write_bytes(data528)
    pid528 = gdb.selected_inferior().pid
    print("GDB528 entry", pid528, i, ctx_ptr, flush=True)
    hits528 = []
    class Load528(gdb.Breakpoint):
        def __init__(self, index):
            self.index528 = index
            super().__init__(f"*(unsigned long long *){ctx_ptr+8*index:#x}",
                             gdb.BP_WATCHPOINT, wp_class=gdb.WP_READ, internal=True)
            self.thread = thread
        def stop(self):
            pc = reg("rip")
            regs = {r:reg(r) for r in "rax rbx rcx rdx rsi rdi rbp rsp r8 r9 r10 r11 r12 r13 r14 r15".split()}
            hits528.append(dict(index=self.index528, pc=pc, delta=pc-rip,
                                before=bytes(read(pc-15,15)).hex(), regs=regs))
            return False
    watches528 = [Load528(j) for j in (2,3)]
''')
marker = "    ret_bp.enabled = False"
edit(obs, marker, '''
    for watch528 in watches528:
        watch528.delete()
    (root518 / f"loads.{i}.json").write_text(json.dumps(hits528, indent=2))
    print("GDB528 return", pid528, i, ctx_ptr, flush=True)
    check({h["index"] for h in hits528} == {2,3}, "missing descriptor reads")
''' + marker)
