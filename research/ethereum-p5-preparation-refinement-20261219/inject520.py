"""Exercise an unwind before preparation in the disposable linked smoke build."""
from pathlib import Path
from observe510 import edit

anchor = "    let warm = PREPARED.get().is_some();"
edit(Path("upstream/bindings/rust/src/aggregate.rs"), anchor, """
    // Only the single cold path of the sequential smoke test. Keep the
    // unwind entirely inside Rust, before the audited allocation is sealed.
    if PREPARED.get().is_none() {
        struct Retry520;
        let result = std::panic::catch_unwind(|| {
            PREPARED.get_or_init(|| std::panic::resume_unwind(Box::new(Retry520)))
        });
        assert!(matches!(result, Err(ref cause) if cause.is::<Retry520>()));
        assert!(PREPARED.get().is_none());
        eprintln!("TRACE520 unwind empty");
    }
""" + anchor)
