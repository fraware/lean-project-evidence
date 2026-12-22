// Test-only adapter for the pinned futex Once. No synchronization is
// introduced between the two threads by the per-thread event buffers.
use std::cell::{Cell, RefCell};
use std::sync::atomic::{AtomicU32, Ordering};
pub struct Recorded(AtomicU32);

thread_local! {
    static TID: Cell<u32> = const { Cell::new(0) };
    static LOG: RefCell<Vec<[u32;6]>> = const { RefCell::new(Vec::new()) };
}
fn mark(code:u32, before:u32, after:u32, success:u32, failure:u32) {
    LOG.with_borrow_mut(|v| v.push([TID.get(),code,before,after,success,failure]));
}
fn flush() {
    LOG.with_borrow(|rows| {
        for row in rows { eprintln!("OP515 {row:?}"); }
    });
}
fn order(o:Ordering)->u32 {
    match o { Ordering::Relaxed => 0, Ordering::Acquire => 1, Ordering::Release => 2,
        _ => panic!("unexpected ordering") }
}
impl Recorded {
    pub const fn new(x:u32)->Self { Self(AtomicU32::new(x)) }
    pub fn get_mut(&mut self)->&mut u32 { self.0.get_mut() }
    pub fn load(&self,o:Ordering)->u32 {
        let v = self.0.load(o);
        if o != Ordering::Relaxed && v == 0 { mark(6,v,v,order(o),0); }
        v
    }
    pub fn compare_exchange_weak(&self, x:u32, y:u32, ok:Ordering, fail:Ordering)->Result<u32,u32> {
        let seen = self.0.compare_exchange_weak(x,y,ok,fail);
        if let Ok(v) = seen { mark(1,v,y,order(ok),order(fail)); }
        seen
    }
    pub fn swap(&self, y:u32, o:Ordering)->u32 {
        let old = self.0.swap(y,o);
        mark(2,old,y,order(o),0);
        old
    }
}
