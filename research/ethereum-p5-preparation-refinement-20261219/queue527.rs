// Appended to the pinned source slice by observe527.py.
// The observer serializes word operations to capture their exact source ID.
use std::sync::{Barrier, Mutex, LazyLock};
use std::sync::atomic::AtomicU32;
use std::cell::Cell;

thread_local! { static TID: Cell<u64> = const { Cell::new(7) }; }
static FILLED: LazyLock<Barrier> = LazyLock::new(|| Barrier::new(2));
static QUEUED: LazyLock<Barrier> = LazyLock::new(|| Barrier::new(2));
static WOKEN: LazyLock<Barrier> = LazyLock::new(|| Barrier::new(2));

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
struct Descriptor {
    slot: usize,
    base: usize,
    len: usize,
    capacity: usize,
}

fn descriptor(v: &Vec<u64>) -> Descriptor {
    Descriptor {
        slot: std::ptr::from_ref(v).addr(),
        base: v.as_ptr().addr(),
        len: v.len(),
        capacity: v.capacity(),
    }
}

// Only compare addresses while both owning vectors are live. The tick
// denotes the slot-write occurrence, not an allocator's generation.
fn authorize(value: &Vec<u64>, tick: usize, recorded: (usize, Descriptor)) -> Option<&[u64]> {
    if (tick, descriptor(value)) != recorded { return None; }
    Some(value.as_slice())
}

struct History {
    last: u64,
    rows: Vec<[u64; 9]>,
    payload: Option<(usize, Descriptor)>,
}

static HISTORY: Mutex<History> = Mutex::new(History {
    last: 0, rows: Vec::new(), payload: None,
});

impl History {
    fn record(&mut self, op: u64, seen: u32, expected: u32, dst: u32, ord: u64, fail: u64) {
        let src = self.last;
        let id = if matches!(op, 2 | 3 | 7) {
            self.last += 1;
            self.last
        } else { 0 };
        self.rows.push([op, TID.get(), src, seen.into(), expected.into(), dst.into(), id, ord, fail]);
    }
}

fn order(o: Ordering) -> u64 {
    match o {
        Ordering::Acquire => 1,
        Ordering::Release => 2,
        Ordering::Relaxed => 0,
        _ => panic!("unexpected order"),
    }
}

pub struct Recorded(AtomicU32);
impl Recorded {
    pub const fn new(x: u32) -> Self { Self(AtomicU32::new(x)) }
    pub fn get_mut(&mut self) -> &mut u32 { self.0.get_mut() }

    fn note(&self, op: u64) {
        HISTORY.lock().unwrap().record(op, 0, 0, 0, 0, 0);
        match op {
            4 => { FILLED.wait(); QUEUED.wait(); }
            8 => { QUEUED.wait(); WOKEN.wait(); }
            10 => { WOKEN.wait(); }
            _ => {}
        }
    }

    pub fn load(&self, ord: Ordering) -> u32 {
        let mut h = HISTORY.lock().unwrap();
        let x = self.0.load(ord);
        h.record(0, x, 0, 0, order(ord), 0);
        x
    }

    pub fn compare_exchange_weak(&self, old: u32, next: u32, ok: Ordering, fail: Ordering)
        -> Result<u32, u32> {
        let mut h = HISTORY.lock().unwrap();
        let result = self.0.compare_exchange_weak(old, next, ok, fail);
        let x = match result { Ok(v) | Err(v) => v };
        h.record(if result.is_ok() {2} else {1}, x, old, next, order(ok), order(fail));
        result
    }

    pub fn swap(&self, next: u32, ord: Ordering) -> u32 {
        let mut h = HISTORY.lock().unwrap();
        let x = self.0.swap(next, ord);
        h.record(if thread::panicking() {7} else {3}, x, 0, next, order(ord), 0);
        x
    }
}

fn on_write(value: &Vec<u64>) {
    let mut h = HISTORY.lock().unwrap();
    assert!(h.payload.is_none());
    h.payload = Some((h.rows.len(), descriptor(value)));
}

fn main() {
    let bytes = std::fs::read("fixtures/actual-guest.prepared.u64le").unwrap();
    assert_eq!(bytes.len(), 8_171_680);
    let words: Vec<u64> = bytes.chunks_exact(8)
        .map(|w| u64::from_le_bytes(w.try_into().unwrap())).collect();
    let original = words.as_ptr().addr();
    let copy = words.clone();
    let lock = OnceLock::<Vec<u64>>::new();
    let word = lock.once.inner.word();
    word.note(6);
    assert_eq!(lock.get_or_try_init(|| Err(73)), Err(73));
    word.note(6);
    let aborted = catch_unwind(AssertUnwindSafe(|| {
        lock.get_or_try_init::<_, ()>(|| std::panic::resume_unwind(Box::new(42_u32)))
    }));
    assert_eq!(aborted.unwrap_err().downcast_ref::<u32>(), Some(&42));

    thread::scope(|scope| {
        let reader = scope.spawn(|| {
            TID.set(19);
            FILLED.wait();
            word.note(6);
            let value = lock.get_or_try_init::<_, ()>(|| panic!("second writer")).unwrap();
            let observed = descriptor(value);
            let recorded = HISTORY.lock().unwrap().payload.unwrap();
            let (tick, published) = recorded;
            assert_eq!(observed, published);
            assert_eq!(observed.base, original);
            assert_eq!(value, &copy);
            assert_ne!(observed.base, copy.as_ptr().addr());
            let alternate = Descriptor { base: copy.as_ptr().addr(), ..observed };
            assert!(authorize(&copy, tick, recorded).is_none());
            assert!(authorize(value, tick + 1, recorded).is_none());
            assert!(authorize(value, tick, (tick, alternate)).is_none());
            let slice = authorize(value, tick, recorded).unwrap();
            assert_eq!(slice.as_ptr().addr(), published.base);
            assert_eq!(slice.len(), published.len);
            assert!(slice.iter().flat_map(|x| x.to_le_bytes()).eq(bytes.iter().copied()));
            word.note(5);
            observed
        });
        word.note(6);
        let value = lock.get_or_try_init(move || Ok::<_, ()>(words)).unwrap();
        assert_eq!(descriptor(value), reader.join().unwrap());
    });

    let h = HISTORY.lock().unwrap();
    let (tick, published) = h.payload.unwrap();
    assert_eq!(h.rows[tick][0], 4);
    eprintln!("fill={tick} words={} capacity={} same_slot=true same_base=true copy_rejected=true",
              published.len, published.capacity);
    for row in &h.rows { println!("{row:?}"); }
    // Only the successful path reaches this point and all readers have joined.
    drop(unsafe { lock.value.into_inner().assume_init() });
}
