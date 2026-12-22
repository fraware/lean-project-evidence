//! Compile the unmodified std futex Once source against a test platform.
//! AtomicU32 is real. Blocking is replaced with yielding.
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
                std::thread::yield_now()
            }
            pub fn futex_wake_all(_: &Futex) {}
        }
    }
}
pub mod pinned {
    include!("futex.rs");
    pub fn snapshot(cell: &Once) -> u32 {
        cell.state_and_queued.load(Relaxed)
    }
}

include!("atomic515.rs");
fn main() {
    use pinned::{Once, snapshot};
    use std::sync::atomic::{AtomicU64, Ordering::Relaxed};
    // Exercise the exclusive API on a separate cell before the shared test.
    use sync::once::OnceExclusiveState;
    let mut exclusive = Once::new();
    assert!(matches!(exclusive.state(), OnceExclusiveState::Incomplete));
    exclusive.set_state(OnceExclusiveState::Poisoned);
    assert_eq!(snapshot(&exclusive), 2);
    let once = Once::new();
    let mut trace = vec![snapshot(&once)];
    let payload = AtomicU64::new(0);
    let fail = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        once.call(true, &mut |state| {
            assert!(!state.inner.is_poisoned());
            trace.push(snapshot(&once));
            let candidate = vec![37_u64; 32];
            std::hint::black_box(&candidate);
            trace.push(snapshot(&once));
            panic!("intentional abort of first initializer");
        })
    }));
    assert!(fail.is_err() && !once.is_completed());
    trace.push(snapshot(&once));
    {
        let gate = std::sync::Barrier::new(2);
        // Keep the barrier alive in the enclosing frame via a nested scope.
        TID.set(1);
        std::thread::scope(|threads| {
            let waiter = threads.spawn(|| {
                TID.set(2);
                gate.wait();
                once.call(true, &mut |_| panic!("second initializer"));
                assert!(once.is_completed());
                assert_eq!(payload.load(Relaxed), 73);
                flush();
                snapshot(&once)
            });
            once.call(true, &mut |state| {
                assert!(state.inner.is_poisoned());
                trace.push(snapshot(&once));
                let candidate = vec![73_u64; 32];
                mark(3,1,1,0,0);
                trace.push(snapshot(&once));
                gate.wait();
                while snapshot(&once) != 5 { std::thread::yield_now(); }
                trace.push(snapshot(&once));
                payload.store(candidate[0], Relaxed);
                mark(4,5,5,0,0);
                trace.push(snapshot(&once));
            });
            trace.push(snapshot(&once));
            trace.push(waiter.join().unwrap());
        });
    }
    assert_eq!(trace, [3,1,1,2,1,1,5,5,0,0]);
    flush();
    println!("def observed512 : List Nat := {trace:?}");
}
