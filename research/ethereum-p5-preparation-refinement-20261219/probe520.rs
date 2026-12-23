//! Probe the pinned branch bodies. The platform supplies an initial state,
//! a deterministic CAS outcome and completion on wake. These are local
//! transition probes, not concurrent executions.
pub use std::cell;
use std::cell::{Cell,RefCell};
use std::sync::atomic::Ordering;
use std::panic::{catch_unwind,AssertUnwindSafe};
pub mod sync {
    pub use std::sync::atomic;
    pub struct OnceState { pub(crate) inner: crate::pinned::OnceState }
    pub mod once { pub enum OnceExclusiveState { Incomplete, Poisoned, Complete } }
}
pub mod sys {
    pub mod sync {
        pub mod futex {
            pub type Futex = crate::Probe;
            pub type Primitive = u32;
            pub fn futex_wait(word: &Futex, _:u32, _:Option<std::time::Duration>) {
                word.value.set(0);
            }
            pub fn futex_wake_all(_: &Futex) {}
        }
    }
}
#[allow(dead_code)]
pub mod pinned {
    include!("futex.rs");
    impl Once {
        pub(crate) fn at(value:u32) -> Self { Self { state_and_queued:Futex::new(value) } }
        pub(crate) fn word(&self) -> &Futex { &self.state_and_queued }
    }
}

fn code(o:Ordering)->u32 {
    match o { Ordering::Acquire=>1, Ordering::Release=>2,
              Ordering::Relaxed=>0, _=>panic!("unsupported ordering") }
}

pub struct Probe { value:Cell<u32>, fail:Cell<bool>, rows:RefCell<Vec<[u32;5]>> }
impl Probe {
    pub const fn new(x:u32)->Self {
        Self{value:Cell::new(x),fail:Cell::new(false),rows:RefCell::new(Vec::new())}
    }
    pub fn get_mut(&mut self)->&mut u32 { self.value.get_mut() }
    pub fn load(&self, order:Ordering)->u32 {
        self.rows.borrow_mut().push([0,self.value.get(),0,code(order),0]);
        self.value.get()
    }
    pub fn compare_exchange_weak(&self,x:u32,y:u32,ok:Ordering,fail:Ordering)
        -> Result<u32,u32> {
        assert_eq!(x,self.value.get());
        let lost=self.fail.get();
        self.rows.borrow_mut().push([if lost {1} else {2},x,y,code(ok),code(fail)]);
        if lost { self.value.set(0); Err(0) } else { self.value.set(y); Ok(x) }
    }
    pub fn swap(&self,y:u32,o:Ordering)->u32 {
        let x=self.value.replace(y);
        self.rows.borrow_mut().push([if std::thread::panicking(){7}else{3},x,y,code(o),0]);
        x
    }
}
fn main() {
    std::panic::set_hook(Box::new(|_|{}));
    let mut table=Vec::new();
    for x in [0,1,2,3,5] {
        for mode in 0..=4 {
            let once=pinned::Once::at(x);
            once.word().fail.set(mode==4);
            let result=catch_unwind(AssertUnwindSafe(|| once.call(true,&mut |p| {
                assert!(x==2 || x==3);
                if mode==1 { p.inner.poison(); }
                if mode==2 { panic!("guard unwind"); }
                if mode==3 { once.word().value.set(5); }
            })));
            assert_eq!(result.is_err(),mode==2 && (x==2 || x==3));
            table.extend(once.word().rows.borrow().iter().copied());
        }
    }
    // A waiter may mark the word before an error or panic releases the guard.
    for panic in [false,true] {
        let once=pinned::Once::at(2);
        let r=catch_unwind(AssertUnwindSafe(|| once.call(true,&mut |p| {
            once.word().value.set(5);
            if panic { panic!("queued unwind"); }
            p.inner.poison();
        })));
        assert_eq!(r.is_err(),panic);
        table.extend(once.word().rows.borrow().iter().copied());
    }
    table.sort_unstable();
    table.dedup();
    println!("def rules520 : List (List Nat) := {table:?}");
}
