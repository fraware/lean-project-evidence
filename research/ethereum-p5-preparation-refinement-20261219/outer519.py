"""Instrument the pinned OnceLock fast paths and futex call in Loom.

Keep the fallible path and call_once_force control flow. Copy out a scalar
inside Loom's checked access interval instead of returning a reference.
"""
from pathlib import Path
import sys

library = Path(sys.argv[1]) / "std/src/sync"
lock = (library / "once_lock.rs").read_text()
once = (library / "once.rs").read_text()
here = Path(__file__).parent
driver = (here / "loom519.rs").read_text()


def method(source, signature):
    if source.count(signature) != 1:
        raise ValueError(signature)
    i = source.index(signature)
    return source[i:source.index("\n    }", i)+6]


def edit(text, old, new):
    if text.count(old) != 1:
        raise ValueError(old)
    return text.replace(old, new)


template = """
use crate::sync::OnceState;
use std::mem::MaybeUninit;
use loom::cell::UnsafeCell;

impl OnceState {
    fn poison(&self) { self.inner.poison(); }
}

struct PublicOnce { inner: pinned::Once }
impl PublicOnce {
    fn is_completed(&self) -> bool {
        let v = self.inner.is_completed();
        EVENTS.with(|e| {
            let mut rows = e.borrow_mut();
            let load = rows.last_mut().expect("missing probe");
            assert_eq!(load[0],0);
            load[0] = 6;
        });
        v
    }

    FORCE
}

struct ObservedLock<T> {
    once: PublicOnce,
    value: UnsafeCell<MaybeUninit<T>>,
}

impl<T: Copy + Into<u32>> ObservedLock<T> {
    fn new() -> Self {
        Self { once: PublicOnce { inner: pinned::Once::new() },
               value: UnsafeCell::new(MaybeUninit::uninit()) }
    }
    INITIALIZED
    GET
    TRY
    INIT
    // Copy within the tracked read. This uses the initialized scalar
    // only on the success path, after the pinned call returned.
    unsafe fn get_unchecked(&self) -> T {
        self.value.with(|p| unsafe { *(&*p).assume_init_ref() })
    }
}
"""
force = edit(method(once, "pub fn call_once_force<F>"), "self.inner.is_completed()", "self.is_completed()")
get = edit(method(lock, "pub fn get(&self) -> Option<&T>"), "Option<&T>", "Option<T>")
attempt = edit(method(lock, "pub fn get_or_try_init<F, E>"), "Result<&T, E>", "Result<T, E>")
init = edit(method(lock, "fn initialize<F, E>"), "unsafe { (&mut *slot.get()).write(value) };",
            """slot.with_mut(|p| unsafe { (&mut *p).write(value); });
                    record([4,0,0,value.into(),0,0]);""")
for k, value in [("FORCE", force), ("INITIALIZED", method(lock,"fn initialized(&self)")),
                 ("GET", get), ("TRY", attempt), ("INIT", init)]:
    template = edit(template, "    " + k + "\n", "    " + value + "\n")
i = driver.index("fn run(once:")
j = driver.index("    assert_ne!(seen,", i)
driver = driver[:i] + template + """
fn run(once: &ObservedLock<u32>, who: u32) -> Capture {
    let seen = once.get_or_try_init(|| Ok::<u32,()>(who)).unwrap();
""" + driver[j:]
driver = edit(driver, "(pinned::Once::new(), AtomicU32::new(0))", "ObservedLock::new()")
for name in ("other", "pair"):
    driver = edit(driver, f"&{name}.0,&{name}.1,", f"&{name},")
print(driver)
