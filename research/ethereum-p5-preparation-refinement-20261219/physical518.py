"""Add an independent scratch allocation ledger and pre-call byte comparison."""
from pathlib import Path
from observe510 import edit

root = Path("upstream/bindings/proved_vm/src")
audit = root / "audit512.rs"
edit(audit, "fn tracked(l: Layout)", """
const WORK_BYTES: usize = 100196 * 8;
static SERIAL: AtomicUsize = AtomicUsize::new(0);
static WORK: [AtomicUsize; 256] = [const { AtomicUsize::new(0) }; 256];
fn scratch(l: Layout) -> bool { l.size() == WORK_BYTES && l.align() == 8 }
pub(super) fn scratch_id(base: usize, len: usize) -> usize {
    assert!(base != 0 && len == WORK_BYTES);
    WORK.iter().position(|a| a.load(SeqCst) == base).expect("scratch not live") + 1
}
fn tracked(l: Layout)""")
edit(audit, "        if tracked(l) && !p.is_null() {", """
        if scratch(l) && !p.is_null() {
            let Some(cell) = WORK.get(SERIAL.fetch_add(1, SeqCst)) else { std::process::abort() };
            cell.store(p.addr(), SeqCst);
        }
        if tracked(l) && !p.is_null() {""")
edit(audit, "        unsafe { self.0.dealloc(p, actual(l)) };", """
        if scratch(l) && !WORK.iter().any(|a| a.compare_exchange(p.addr(), 0, SeqCst, SeqCst).is_ok()) {
            std::process::abort();
        }
        unsafe { self.0.dealloc(p, actual(l)) };""")
vm = root / "lib.rs"
before = '    eprintln!("WIRE516 {:?}", ctx);'
edit(vm, before, """
    let work_id = audit512::scratch_id(work.as_ptr().addr(), work.len()*8);
    assert!(work.iter().all(|w| *w == 0));
    if let Some(dir) = std::env::var_os("LPE_DUMP") {
        let path = std::path::PathBuf::from(dir);
        std::fs::write(path.join("proof518.bin"), proof).unwrap();
        let encoded: Vec<u8> = ctx.iter().flat_map(|x| x.to_le_bytes()).collect();
        std::fs::write(path.join("ctx518.bin"), encoded).unwrap();
    }
    eprintln!("TRACE518 work {} {:p}", work_id, work.as_ptr());
""" + before)
after = '    eprintln!("TRACE514 typed call {}", ok as u8);'
edit(vm, after, """
    assert_eq!(audit512::scratch_id(work.as_ptr().addr(), work.len()*8),work_id);
    eprintln!("TRACE518 retained {}",work_id);
""" + after)
gdb = Path("observe.py")
at = "    entry_ctx = read(ctx_ptr, 80)"
edit(gdb,at,at+"""
    import os
    from pathlib import Path
    root518 = Path(os.environ["LPE_DUMP"])
    check(bytes(entry_ctx) == (root518 / "ctx518.bin").read_bytes(), "typed header drift")
    check(bytes(proof515) == (root518 / "proof518.bin").read_bytes(), "proof source drift")
    print("PASS 518 caller bytes", len(entry_ctx), len(proof515), hex(work_ptr))
""")
