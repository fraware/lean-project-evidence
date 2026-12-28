// Appended to the pinned OnceLock source slice in the test build.
use std::cell::RefCell;
use std::sync::atomic::AtomicU32;
use std::time::Duration;

thread_local! {
    static LOG: RefCell<Vec<[u32;5]>> = const { RefCell::new(Vec::new()) };
}

fn record(row: [u32;5]) { LOG.with(|log| log.borrow_mut().push(row)); }
fn finish_log() -> Vec<[u32;5]> { LOG.with(|log| log.take()) }

pub struct Recorded(AtomicU32);

impl Recorded {
    pub const fn new(x: u32) -> Self { Self(AtomicU32::new(x)) }
    pub fn get_mut(&mut self) -> &mut u32 { self.0.get_mut() }

    fn note(&self, event: u64) {
        assert_eq!(event, 4, "a read-only observer never parks");
    }

    pub fn load(&self, order: Ordering) -> u32 {
        assert_eq!(order, Ordering::Acquire);
        let x = self.0.load(order);
        record([0,x,0,0,0]);
        x
    }

    pub fn compare_exchange_weak(&self, old: u32, new: u32, ok: Ordering, fail: Ordering)
        -> Result<u32,u32> {
        assert_eq!(ok, if new == old + 4 { Ordering::Relaxed } else { Ordering::Acquire });
        assert_eq!(fail, Ordering::Acquire);
        let answer = self.0.compare_exchange_weak(old, new, ok, fail);
        let observed = match answer { Ok(x) | Err(x) => x };
        record([1,observed,old,new,u32::from(answer.is_ok())]);
        answer
    }

    pub fn swap(&self, next: u32, order: Ordering) -> u32 {
        assert_eq!(order, Ordering::Release);
        let old = self.0.swap(next, order);
        record([2,old,0,next,0]);
        old
    }
}

fn main() {
    for round in 0..24 {
        let lock = OnceLock::<u64>::new();
        thread::scope(|scope| {
            let observer = scope.spawn(|| {
                if round % 4 == 0 { thread::sleep(Duration::from_millis(6)); }
                let x = lock.get().copied();
                assert!(x.is_none() || x == Some(71));
                finish_log()
            });
            if round % 4 == 1 { thread::sleep(Duration::from_millis(3)); }
            assert_eq!(lock.get_or_try_init(|| {
                if round % 4 == 2 { thread::sleep(Duration::from_millis(3)); }
                Err(73)
            }), Err(73));
            if round % 4 == 3 { thread::sleep(Duration::from_millis(3)); }
            let aborted = catch_unwind(AssertUnwindSafe(|| {
                lock.get_or_try_init::<_, ()>(|| std::panic::resume_unwind(Box::new(42_u32)))
            }));
            assert_eq!(aborted.unwrap_err().downcast_ref::<u32>(), Some(&42));
            assert_eq!(lock.get_or_try_init::<_, ()>(|| Ok(71)), Ok(&71));
            let left = finish_log();
            let right = observer.join().unwrap();
            println!("[{:?},{:?}]", left, right);
        });
    }
}
