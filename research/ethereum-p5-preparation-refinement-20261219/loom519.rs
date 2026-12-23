//! Compile the unmodified std futex Once source against a test platform.
//! Loom models atomic operations. Blocking is replaced with yielding.
pub use std::cell;
pub mod sync {
    pub use std::sync::atomic;
    pub struct OnceState { pub(crate) inner: crate::pinned::OnceState }
    pub mod once {
        pub enum OnceExclusiveState { Incomplete, Poisoned, Complete }
    }
}
pub mod sys {
    pub mod sync {
        pub mod futex {
            pub type Futex = crate::Recorded;
            pub type Primitive = u32;
            pub fn futex_wait(_: &Futex, _: u32, _: Option<std::time::Duration>) {
                loom::thread::yield_now()
            }
            pub fn futex_wake_all(_: &Futex) {}
        }
    }
}
#[allow(dead_code)]
pub mod pinned {
    include!("futex.rs");
    pub fn snapshot(cell: &Once) -> u32 {
        cell.state_and_queued.load(Relaxed)
    }
}


use loom::sync::{Arc, atomic::{AtomicU32, Ordering}};
use std::cell::RefCell;

loom::thread_local! {
    static EVENTS: RefCell<Vec<[u32; 6]>> = RefCell::new(Vec::new());
    static ZERO: RefCell<bool> = RefCell::new(false);
    static MODS: RefCell<Vec<(u32,u32)>> = RefCell::new(Vec::new());
}

// kind, expected, desired, returned, success/load/swap order, failure order.
// Only the three orders used by the pinned call are admitted.
fn order_id(o: Ordering) -> u32 {
    match o {
        Ordering::Relaxed => 0,
        Ordering::Acquire => 1,
        Ordering::Release => 2,
        _ => panic!("unexpected ordering"),
    }
}

fn record(row: [u32; 6]) {
    EVENTS.with(|e| e.borrow_mut().push(row));
}

pub struct Recorded(AtomicU32);
impl Recorded {
    pub fn new(v: u32) -> Self { Self(AtomicU32::new(v)) }
    pub fn get_mut(&mut self) -> &mut u32 { unreachable!("exclusive API outside harness") }
    pub fn load(&self, order: Ordering) -> u32 {
        let o = if cfg!(feature="no_acquire") { Ordering::Relaxed } else { order };
        let value = self.0.load(o);
        record([0,0,0,value,order_id(o),0]);
        if value == 0 { ZERO.with(|z| *z.borrow_mut() = true); }
        value
    }
    pub fn compare_exchange_weak(&self, old:u32, new:u32, ok:Ordering, fail:Ordering)
        -> Result<u32,u32> {
        let o = if cfg!(feature="no_acquire") { Ordering::Relaxed } else { fail };
        let res = self.0.compare_exchange_weak(old,new,ok,o);
        let (kind, returned) = match res { Ok(v) => (2,v), Err(v) => (1,v) };
        record([kind,old,new,returned,order_id(ok),order_id(o)]);
        if let Ok(v) = res { MODS.with(|m| m.borrow_mut().push((v,new))); }
        if res == Err(0) { ZERO.with(|z| *z.borrow_mut() = true); }
        res
    }
    pub fn swap(&self, new:u32, order:Ordering) -> u32 {
        let o = if cfg!(feature="no_release") { Ordering::Relaxed } else { order };
        let old = self.0.swap(new,o);
        record([3,0,new,old,order_id(o),0]);
        MODS.with(|m| m.borrow_mut().push((old,new)));
        old
    }
}

// Read before join, so the join cannot publish the payload to the reader.
type Capture = (Vec<(u32,u32)>, bool, Vec<[u32;6]>);
fn run(once:&pinned::Once, data:&AtomicU32, who:u32) -> Capture {
    once.call(true, &mut |_| {
        assert_eq!(data.swap(who,Ordering::Relaxed),0,"duplicate owner");
        record([4,0,0,who,0,0]);
    });
    let seen = data.load(Ordering::Relaxed);
    assert_ne!(seen,0,"stale payload");
    record([5,0,0,seen,0,0]);
    let completed = ZERO.with(|z| *z.borrow());
    assert_eq!(completed, who != seen);
    (MODS.with(|m| std::mem::take(&mut *m.borrow_mut())), completed,
     EVENTS.with(|e| std::mem::take(&mut *e.borrow_mut())))
}

fn main() {
    loom::model(|| {
        let pair = Arc::new((pinned::Once::new(), AtomicU32::new(0)));
        let other = pair.clone();
        let child = loom::thread::spawn(move || run(&other.0,&other.1,2));
        let (a, read_a, left) = run(&pair.0,&pair.1,1);
        let (b, read_b, right) = child.join().unwrap();
        assert_ne!(read_a, read_b);
        let reader = if read_a { 1 } else { 2 };
        // This two-caller, no-panic experiment has a unique matching
        // successor at each step. Preserve each thread's local order.
        let mut streams = [a.into_iter().peekable(),b.into_iter().peekable()];
        let mut current = 3;
        let mut trace = Vec::new();
        while current != 0 {
            let mut candidates = Vec::new();
            for (i,s) in streams.iter_mut().enumerate() {
                if s.peek().is_some_and(|v| v.0 == current) { candidates.push(i); }
            }
            assert_eq!(candidates.len(),1);
            let i = candidates[0];
            let (old,new) = streams[i].next().unwrap();
            trace.push([i as u32+1,old,new]);
            current = new;
        }
        assert!(streams.iter_mut().all(|s| s.next().is_none()));
        assert_ne!(reader, trace.last().unwrap()[0]);
        println!("GRAPH519 [{reader},{trace:?},{left:?},{right:?}]");
        println!("READ518 {reader} {trace:?}");
        println!("EXEC517 {trace:?}");
    });
}
