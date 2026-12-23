"""Assemble the retry harness from exact, workflow-pinned Rust library files."""
from pathlib import Path
import sys

library = Path(sys.argv[1]) / "std/src"
out = Path("src")
lock = (library / "sync/once_lock.rs").read_text()
once = (library / "sync/once.rs").read_text()
futex = (library / "sys/sync/once/futex.rs").read_text()


def section(text, signature):
    if text.count(signature) != 1:
        raise ValueError(signature)
    i = text.index(signature)
    return text[i:text.index("\n    }", i) + 6]


def edit(text, old, new):
    if text.count(old) != 1:
        raise ValueError(old)
    return text.replace(old, new)


(out / "futex.rs").write_text(futex)
init = section(lock, "fn initialize<F, E>")
write = "unsafe { (&mut *slot.get()).write(value) };"
init = edit(init, write, write + "\n                    self.once.inner.word().note(4);")
methods = [section(lock, sig) for sig in (
    "pub const fn new() -> OnceLock<T>", "fn initialized(&self)",
    "pub fn get(&self) -> Option<&T>", "pub fn get_or_try_init<F, E>",
    "pub unsafe fn get_unchecked(&self)")]
bounds = ["unsafe impl<T: Sync + Send> Sync for OnceLock<T> {}",
          "unsafe impl<T: Send> Send for OnceLock<T> {}"]
for bound in bounds:
    if lock.count(bound) != 1:
        raise ValueError(bound)
template = (Path(__file__).parent / "retry520.rs").read_text()
template = edit(template, "/* FORCE */", section(once, "pub fn call_once_force<F>"))
template = edit(template, "/* METHODS */", "\n".join(methods + [init]))
template = edit(template, "/* BOUNDS */", "\n".join(bounds))
(out / "main.rs").write_text(template)
