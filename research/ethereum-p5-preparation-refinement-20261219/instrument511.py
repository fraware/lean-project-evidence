"""Instrument the disposable P4 checkout, restoring the panic hook before linking."""
from pathlib import Path
import subprocess
import sys
from group_tests import extract, MUTANTS

HERE = Path(__file__).parent


def replace(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f"source mismatch {old!r}")
    return text.replace(old, new)


def main(root):
    rs = root / "formal/Bridge/rustc_vm/vm/src/program.rs"
    src = rs.read_text()
    loop, sort = extract(src)
    validator = (HERE / "validator511.rs").read_text()
    driver = (HERE / "stress511.rs.in").read_text()
    driver = driver.replace("@LOOP@", loop).replace("@SORT@", sort) + validator
    for label in ["original", *MUTANTS]:
        text = driver if label == "original" else replace(driver, *MUTANTS[label])
        Path("stress.rs").write_text(text)
        subprocess.run(["rustc", "+1.100.1", "--edition=2024", "-O", "-Dwarnings",
                        "stress.rs", "-o", "stress"], check=True)
        run = subprocess.run(["./stress"], text=True, capture_output=True, timeout=180)
        if label == "original":
            run.check_returncode()
            print(run.stdout.strip(), flush=True)
        elif run.returncode == 0 or not any(x in run.stderr for x in ["\ncollection\n", "\norder\n"]):
            raise RuntimeError(f"mutation check {label}: {run.stderr}")
        else:
            print("rejected", label, flush=True)

    caller = root / "bindings/rust/src/aggregate.rs"
    original = caller.read_text()
    hook = """PREPARED.get_or_init(|| {
        let attempt = ATTEMPTS_511.fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        let candidate = proved_vm::prepare(canonical);
        assert!(attempt != 0, "intentional first initializer panic");
        candidate
    })"""
    instrumented = replace(original, "PREPARED.get_or_init(|| proved_vm::prepare(canonical))", hook)
    instrumented += "\nstatic ATTEMPTS_511: std::sync::atomic::AtomicUsize = std::sync::atomic::AtomicUsize::new(0);\n"
    try:
        caller.write_text(instrumented + (HERE / "cache511.rs.in").read_text())
        subprocess.run(["cargo", "+1.100.1", "test", "--release", "--locked", "-p", "lean-pq",
                        "--lib", "publication511::cold_race_and_lifetime", "--", "--nocapture"],
                       cwd=root / "bindings", check=True, timeout=600)
    finally:
        caller.write_text(original)
    if caller.read_text() != original:
        raise RuntimeError("test hook persisted")

    checks = """        assert!(check_groups_511(block, &members, false));
        dump_511(block, &members, false);
""" + sort + """
        assert!(check_groups_511(block, &members, true));
        dump_511(block, &members, true);"""
    rs.write_text(replace(src, sort, checks) + "\n" + validator + (HERE / "dump511.rs.in").read_text())


if __name__ == "__main__":
    main(Path(sys.argv[1]))
