"""Instrument the P5.11 disposable checkout after observe510.py."""
from pathlib import Path
from observe510 import edit
import sys

root = Path(sys.argv[1])
lib = root / "bindings/rust/src/lib.rs"
edit(lib, "static ALLOCATOR: allocator::Jemalloc = allocator::Jemalloc;",
     "static ALLOCATOR: proved_vm::audit512::Audit<allocator::Jemalloc> = proved_vm::audit512::Audit(allocator::Jemalloc);")
(root / "bindings/proved_vm/src/audit512.rs").write_text(Path(__file__).with_name("allocator512.rs").read_text())
vm = root / "bindings/proved_vm/src/lib.rs"
edit(vm, "    Prepared(v)", """
    let id = generation512(&v);
    assert_eq!(v.as_ptr().addr() % 4096, 0);
    assert_eq!(v.capacity() * 8 % 4096, 0);
    // SAFETY: the allocator isolates this entire allocation on private pages.
    // The test cache retains it to process exit. Never mutate or resize it.
    unsafe {
        assert_eq!(getpagesize(), 4096);
        assert_eq!(mprotect(v.as_ptr().cast(), v.capacity() * 8, 1), 0);
    }
    eprintln!("TRACE512 seal {} {:p} {}", id, v.as_ptr(), v.capacity());
    Prepared(v)""")
edit(vm, 'extern "C" {', """
/// Disposable generation tracking for the P5.12 native evidence job.
pub mod audit512;
fn generation512(v: &Vec<u64>) -> usize {
    let id = audit512::lpe_generation_512(v.as_ptr().addr(), v.capacity() * 8);
    assert_ne!(id, 0);
    id
}

extern "C" {
    fn mprotect(base: *const u8, len: usize, prot: i32) -> i32;
    fn getpagesize() -> i32;""")
edit(vm, "    unsafe { leanvm_verify(ctx.as_mut_ptr()) == 1 }", """
    let id = generation512(&prepared.0);
    eprintln!("TRACE512 enter {} {:p} {}", id, prepared.0.as_ptr(), prepared.0.capacity());
    let ok = unsafe { leanvm_verify(ctx.as_mut_ptr()) == 1 };
    assert_eq!(id, generation512(&prepared.0));
    eprintln!("TRACE512 leave {} {:p} {}", id, prepared.0.as_ptr(), prepared.0.capacity());
    ok""")
program = root / "formal/Bridge/rustc_vm/vm/src/program.rs"
edit(program, "        let mut members = BTreeMap", """
        extern crate std;
        let mut shadow = std::collections::HashMap::<u64, Vec<u64>>::new();
        let mut growth = 0usize;
        let mut members = BTreeMap""")
edit(program, "            members.entry(word).or_default().push(position as u64);", """
            let expected = shadow.entry(word).or_default();
            let cell = members.entry(word).or_default();
            assert_eq!(cell.as_slice(), expected.as_slice());
            let cap = cell.capacity();
            cell.push(position as u64);
            expected.push(position as u64);
            assert_eq!(cell.as_slice(), expected.as_slice());
            assert!(cell.capacity() >= cell.len());
            growth += usize::from(cell.capacity() != cap);
            assert_eq!(members.len(), shadow.len());""")
edit(program, "        let mut members: Vec<(u64, Vec<u64>)> = members.into_iter().collect();", """
        assert!(members.iter().all(|(k, v)| shadow.get(k) == Some(v)));
        let total: usize = shadow.values().map(Vec::len).sum();
        std::eprintln!("STEP512 {} {} {}", total, shadow.len(), growth);
        let mut members: Vec<(u64, Vec<u64>)> = members.into_iter().collect();""")
observer = Path("observe.py")
edit(observer, "def mapped(", """
def sealed(base):
    end = base + 9207808
    pid = gdb.selected_inferior().pid
    with open(f"/proc/{pid}/maps") as f:
        for line in f:
            bounds, mode, *_ = line.split()
            lo, hi = (int(x, 16) for x in bounds.split("-"))
            if lo <= base < hi:
                check(mode == "r--p", f"wrong mapping {mode}")
                base = min(end, hi)
                if base == end:
                    return
    raise RuntimeError("allocation has unmapped pages")

def mapped(""")
edit(observer, "    entry_ctx = read(ctx_ptr, 80)", """
    sealed(program_ptr)
    try:
        sealed(work_ptr)
    except RuntimeError as err:
        if "wrong mapping" not in str(err):
            raise
        print("PASS 512 rejected writable control", i)
    else:
        raise RuntimeError("work buffer unexpectedly accepted as read-only")
    for address, size in [(proof_ptr, proof_len), (ctx_ptr, 80), (work_ptr, work_words * 8)]:
        check(address + size <= program_ptr or program_ptr + 9207808 <= address, "capacity overlap")
    entry_ctx = read(ctx_ptr, 80)""")
edit(observer, "    ret_bp.enabled = False", """
    sealed(program_ptr)
    print("PASS 512 read-only full allocation at entry and return", i)
    ret_bp.enabled = False""")
