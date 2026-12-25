"""Adapt only the observer environment in the extracted test crate."""
from pathlib import Path
import sys

path = Path("src/main.rs")
s = path.read_text()
def edit(old, new):
    global s
    if s.count(old) != 1:
        raise RuntimeError(old)
    s = s.replace(old, new)

edit("word.wait(|x| x == v);", """assert_eq!(v, 5);
                word.note(8);
                word.wait(|x| x == v);
                word.note(9);""")
edit("word.changed.notify_all();", "word.note(10); word.changed.notify_all();")
# Give logical reader 3 its own thread, distinct from the main thread.
edit("    TID.with(|t|t.set(3));", """    let (base,generation) = thread::scope(|scope| scope.spawn(|| {
    TID.with(|t|t.set(3));""")
edit("    let log = word.log.lock()", """    (base,generation)
    }).join().unwrap());
    let log = word.log.lock()""")
path.write_text(s)
edit("word.wait(|x| x == v);", "// scripted wait return")
edit("word.note(10); word.changed.notify_all();", "word.note(10);")
edit("use std::sync::{Mutex, Condvar, atomic::{AtomicU32, Ordering}};", "use std::sync::atomic::Ordering;")
edit("use std::cell::{Cell, UnsafeCell};", "use std::cell::UnsafeCell;")
edit("mod bridge514;\n#[cfg(not(miri))]\nmod allocation520;", "")
s = s[:s.index("thread_local!")] + s[s.index("impl OnceState {"):s.index("impl<T> Drop for OnceLock")]
Path("src/replay.rs").write_text(s + Path(sys.argv[1]).read_text())
