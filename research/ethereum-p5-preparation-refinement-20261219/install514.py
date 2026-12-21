"""Install the same typed bridge in the Miri harness and disposable linked caller."""
from pathlib import Path
import sys
from observe510 import edit

here = Path(__file__).parent
bridge = (here / "bridge514.rs").read_text()
if sys.argv[1] == "semantic":
    src = Path("semantic/src")
    (src / "bridge514.rs").write_text(bridge)
    tests = (here / "tests514.rs.in").read_text()
    edit(src / "main.rs", "fn main() {", tests + "\nfn main() {")
    edit(src / "main.rs", "    publish(&xs);",
         "    publish(&xs);\n    occupied_updates();\n    roundtrip(&native_vm::prepare(&xs));")
elif sys.argv[1] == "native":
    src = Path("upstream/bindings/proved_vm/src")
    (src / "bridge514.rs").write_text(bridge)
    vm = src / "lib.rs"
    edit(vm, 'extern "C" {', 'mod bridge514;\nextern "C" {')
    edit(vm, "fn leanvm_verify(ctx: *mut u64)", "fn leanvm_verify(ctx: *mut bridge514::Context<'_>)")
    edit(vm, "let mut ctx: [u64; 10]", "let ctx: [u64; 10]")
    for name in ("proof", "prepared.0"):
        edit(vm, f"{name}.as_ptr() as u64,", f"{name}.as_ptr().addr() as u64,")
    edit(vm, "work.as_mut_ptr() as u64,", "work.as_ptr().addr() as u64,")
    edit(vm, "    let ok = unsafe { leanvm_verify(ctx.as_mut_ptr()) == 1 };", """
    let ok = bridge514::dispatch(ctx, proof, &prepared.0,
        [limb(0), limb(1), limb(2), limb(3)], &mut work, |typed| {
        // SAFETY: the three borrowed ranges are live and the assembly must
        // honor the original bounds, mutability, and synchronous return ABI.
        unsafe { leanvm_verify(typed) }
    }) == Some(1);
    eprintln!("TRACE514 typed call {}", ok as u8);""")
else:
    raise ValueError("expected semantic or native")
