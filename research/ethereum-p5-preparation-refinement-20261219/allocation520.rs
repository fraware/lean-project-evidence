//! Finite test-only allocation history. Never allocate or panic in allocator hooks.
//! GlobalAlloc's default realloc uses allocate/copy/deallocate.
use std::alloc::{GlobalAlloc, Layout, System};
use std::sync::atomic::{AtomicUsize, Ordering::SeqCst};

struct Audit;
const N: usize = 32768;
static COUNT: AtomicUsize = AtomicUsize::new(0);
static BASE: [AtomicUsize;N] = [const {AtomicUsize::new(0)};N];
static SIZE: [AtomicUsize;N] = [const {AtomicUsize::new(0)};N];
static DEAD: [AtomicUsize;N] = [const {AtomicUsize::new(0)};N];

#[global_allocator]
static ALLOC: Audit = Audit;

// SAFETY: all successful allocations and matching frees use System with
// the supplied Layout. Atomic bookkeeping never touches the payload.
unsafe impl GlobalAlloc for Audit {
    unsafe fn alloc(&self, layout:Layout) -> *mut u8 {
        let p = unsafe { System.alloc(layout) };
        if !p.is_null() {
            let i = COUNT.fetch_add(1,SeqCst);
            if i >= N { std::process::abort() }
            SIZE[i].store(layout.size(),SeqCst);
            BASE[i].store(p.addr(),SeqCst);
        }
        p
    }
    unsafe fn dealloc(&self, p:*mut u8, layout:Layout) {
        let Some(i) = (0..COUNT.load(SeqCst).min(N)).rev().find(|i|
            BASE[*i].load(SeqCst)==p.addr() && DEAD[*i].load(SeqCst)==0)
            else { std::process::abort() };
        if SIZE[i].load(SeqCst)!=layout.size() || DEAD[i].swap(1,SeqCst)!=0 {
            std::process::abort();
        }
        unsafe { System.dealloc(p,layout) };
    }
}

pub fn live(base:usize,size:usize) -> usize {
    let i = (0..COUNT.load(SeqCst)).rev().find(|i| BASE[*i].load(SeqCst)==base)
        .expect("untracked allocation");
    assert_eq!(DEAD[i].load(SeqCst),0);
    assert_eq!(SIZE[i].load(SeqCst),size);
    i+1
}
pub fn retired(id:usize,base:usize) {
    assert_eq!(BASE[id-1].load(SeqCst),base);
    assert_eq!(DEAD[id-1].load(SeqCst),1);
}
