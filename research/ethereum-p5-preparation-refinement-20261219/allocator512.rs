// Disposable Linux x86-64 harness. Only the exact observed capacity gets
// a stronger alignment. The underlying allocator is still Jemalloc.
use std::alloc::{GlobalAlloc, Layout};
use std::sync::atomic::{AtomicUsize, Ordering::SeqCst};

/// Forward to the configured allocator, isolating the target capacity.
pub struct Audit<A>(pub A);
const SIZE: usize = 9_207_808;
static NEXT: AtomicUsize = AtomicUsize::new(0);
static LIVE: [AtomicUsize; 256] = [const { AtomicUsize::new(0) }; 256];
fn tracked(l: Layout) -> bool { l.size() == SIZE && l.align() == 8 }
fn actual(l: Layout) -> Layout {
    if tracked(l) {
        // SAFETY: fixed page alignment and a page multiple below isize::MAX.
        unsafe { Layout::from_size_align_unchecked(SIZE, 4096) }
    } else { l }
}

// SAFETY: every allocation/deallocation uses the same translated layout.
// The default realloc uses this wrapper's alloc, copy and dealloc.
unsafe impl<A: GlobalAlloc> GlobalAlloc for Audit<A> {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        let p = unsafe { self.0.alloc(actual(l)) };
        if tracked(l) && !p.is_null() {
            let Some(cell) = LIVE.get(NEXT.fetch_add(1, SeqCst)) else { std::process::abort() };
            cell.store(p.addr(), SeqCst);
        }
        p
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        if tracked(l) && !LIVE.iter().any(|a| a.compare_exchange(p.addr(), 0, SeqCst, SeqCst).is_ok()) {
            std::process::abort();
        }
        unsafe { self.0.dealloc(p, actual(l)) };
    }
}

// Allocation IDs are never recycled. Zero means absent.
pub(super) fn lpe_generation_512(base: usize, size: usize) -> usize {
    if base == 0 || size != SIZE { return 0; }
    LIVE.iter().position(|a| a.load(SeqCst) == base).map_or(0, |i| i + 1)
}
