// Test-only adapter for System. Preserve the requested layout exactly.
use std::alloc::{GlobalAlloc, Layout};
use std::sync::atomic::{AtomicUsize, Ordering::SeqCst};

/// Forward to the configured allocator, isolating the target capacity.
pub struct Audit<A>(pub A);
const SIZE: usize = 512;
static NEXT: AtomicUsize = AtomicUsize::new(0);
static LIVE: [AtomicUsize; 256] = [const { AtomicUsize::new(0) }; 256];
fn tracked(l: Layout) -> bool { l.size() == SIZE && l.align() == 8 }
// SAFETY: every allocation/deallocation uses the same layout.
// The default realloc uses this wrapper's alloc, copy and dealloc.
unsafe impl<A: GlobalAlloc> GlobalAlloc for Audit<A> {
    unsafe fn alloc(&self, l: Layout) -> *mut u8 {
        let p = unsafe { self.0.alloc(l) };
        if tracked(l) && !p.is_null() {
            let i = NEXT.fetch_add(1, SeqCst);
            let Some(cell) = LIVE.get(i) else { std::process::abort() };
            cell.store(p.addr(), SeqCst);
            event(i+1, p.addr(), 0);
        }
        p
    }
    unsafe fn dealloc(&self, p: *mut u8, l: Layout) {
        let base = p.addr();
        let id = if tracked(l) {
            let Some(i) = LIVE.iter().position(|a| a.compare_exchange(base, 0, SeqCst, SeqCst).is_ok())
                else { std::process::abort() };
            Some(i+1)
        } else { None };
        unsafe { self.0.dealloc(p, l) };
        if let Some(ticket) = id { event(ticket, base, 5); }
    }
}

// Allocation IDs are never recycled. Zero means absent.
pub(super) fn lpe_generation_512(base: usize, size: usize) -> usize {
    if base == 0 || size != SIZE { return 0; }
    LIVE.iter().position(|a| a.load(SeqCst) == base).map_or(0, |i| i + 1)
}

// Fixed storage prevents recursion into GlobalAlloc. Read only after join and drop.
// The index orders diagnostic events, not the underlying OnceLock atomics.
static USED: AtomicUsize = AtomicUsize::new(0);
static LOG: [[AtomicUsize;3]; 520] = [const { [const { AtomicUsize::new(0) };3] };520];
pub(super) fn event(id: usize, base: usize, op: usize) {
    let Some(row) = LOG.get(USED.fetch_add(1, SeqCst)) else { std::process::abort() };
    row[0].store(id, SeqCst);
    row[1].store(base, SeqCst);
    row[2].store(op, SeqCst);
}
pub(super) fn report_ordered(keys: [usize; 3]) {
    for row in &LOG[..USED.load(SeqCst)] {
        let id = row[0].load(SeqCst);
        if let Some(idx) = keys.iter().position(|k| *k == id) {
            println!("EVENT {idx} {id} {} {SIZE} {}", row[1].load(SeqCst), row[2].load(SeqCst));
        }
    }
}
pub(super) fn live(id: usize) -> bool { LIVE[id-1].load(SeqCst) != 0 }
