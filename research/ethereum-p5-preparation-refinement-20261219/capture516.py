"""Instrument the caller before dispatch, and read the actual wire at machine entry."""
from pathlib import Path
from observe510 import edit

caller = Path("upstream/bindings/proved_vm/src/lib.rs")
at = "    let ok = bridge514::dispatch(ctx,"
edit(caller, at, '    eprintln!("WIRE516 {:?}", ctx);\n' + at)
gdb = Path("observe.py")
at = "    entry_ctx = read(ctx_ptr, 80)"
edit(gdb, at, at + """
    print("RAW516", ctx_ptr, bytes(entry_ctx).hex())
""")
