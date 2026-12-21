"""Instrument only the disposable checkout after the reviewed P4 patch."""
from pathlib import Path
import sys
import textwrap


def edit(path, old, new):
    s = path.read_text()
    if s.count(old) != 1:
        raise ValueError(f"source mismatch: {path} {old}")
    path.write_text(s.replace(old, new))


def main(root, p4):
    vm = root / "proved_vm/src/lib.rs"
    edit(vm, "    Prepared(native_vm::prepare(bytecode))", """
    let v = native_vm::prepare(bytecode);
    // Capture input and output in the disposable runner, prior to publication.
    for (name, data) in [("guest", bytecode), ("allocated", v.as_slice())] {
        let path = std::path::PathBuf::from(std::env::var_os("LPE_DUMP").unwrap()).join(name);
        let mut f = std::io::BufWriter::new(std::fs::File::create_new(path).unwrap());
        for w in data { std::io::Write::write_all(&mut f, &w.to_le_bytes()).unwrap(); }
        std::io::Write::flush(&mut f).unwrap();
    }
    eprintln!("TRACE510 alloc {:p} {} {:p} {} {}", bytecode.as_ptr(), bytecode.len(),
              v.as_ptr(), v.len(), v.capacity());
    Prepared(v)""")
    edit(vm, "    let mut work = vec![0u64; WORK_WORDS];", """
    eprintln!("TRACE510 use {:p} {:p} {}", prepared, prepared.0.as_ptr(), prepared.0.len());
    let mut work = vec![0u64; WORK_WORDS];""")
    edit(root / "rust/src/aggregate.rs",
         "    Some(PREPARED.get_or_init(|| proved_vm::prepare(canonical)))", """
    let warm = PREPARED.get().is_some();
    let value = PREPARED.get_or_init(|| proved_vm::prepare(canonical));
    eprintln!("TRACE510 cache {} {:p} {:p} {} {:p}", warm as u8, caller.as_ptr(),
              canonical.as_ptr(), caller.len(), value);
    Some(value)""")
    smoke = root / "native/scripts/aggregate-smoke.py"
    invoke, = [l for l in smoke.read_text().splitlines()
               if l.startswith("assert lib.lpq_aggregate_from_bytes(")]
    destroy = "lib.lpq_aggregate_destroy(received)"
    edit(smoke, destroy, destroy + "\nreceived = c.c_void_p()\n" + invoke + "\n" + destroy)
    # Reuse the P4 entry and return checks for each invocation.
    s = (p4 / "gdb_positive_entry.py").read_text()
    pre, body = s.split('gdb.execute("run", to_string=True)\n')
    body, last = body.rsplit('gdb.execute("continue", to_string=True)\n', 1)
    body = body.replace("bp.delete()", "bp.enabled = False")
    body = body.replace("out_path.write_text", 'out_path.with_suffix(f".{i}.json").write_text')
    Path("observe.py").write_text(pre + 'for i in range(2):\n    bp.enabled = True\n'
        '    gdb.execute("run" if i == 0 else "continue", to_string=True)\n'
        + textwrap.indent(body, "    ") + 'gdb.execute("continue", to_string=True)\n' + last)


if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
