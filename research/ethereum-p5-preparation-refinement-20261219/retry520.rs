//! Source-slice experiment. Observer mutex orders all accesses to this one
//! word. It supplies unambiguous modification IDs, not weak-memory coverage.
pub use std::cell;
use std::cell::{Cell, UnsafeCell};
use std::marker::PhantomData;
use std::mem::MaybeUninit;
use std::sync::{Mutex, Condvar, atomic::{AtomicU32, Ordering}};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::thread;
use crate::sync::OnceState;
mod bridge514;
#[cfg(not(miri))]
mod allocation520;

pub mod sync {
    pub use std::sync::atomic;
    pub struct OnceState { pub(crate) inner: crate::pinned::OnceState }
    pub mod once { pub enum OnceExclusiveState { Incomplete, Poisoned, Complete } }
}
pub mod sys {
    pub mod sync {
        pub mod futex {
            pub type Futex = crate::Recorded;
            pub type Primitive = u32;
            pub fn futex_wait(word: &Futex, v: u32, _: Option<std::time::Duration>) {
                word.wait(|x| x == v);
            }
            pub fn futex_wake_all(word: &Futex) { word.changed.notify_all(); }
        }
    }
}
#[allow(dead_code)]
pub mod pinned {
    include!("futex.rs");
    impl Once {
        pub(crate) fn word(&self) -> &Futex { &self.state_and_queued }
    }
}

thread_local! { static TID: Cell<u32> = const { Cell::new(0) }; }

#[derive(Default)]
struct Log { id: u32, rows: Vec<[u32;9]> }

impl Log {
    // op, tid, source ID, observed, expected, desired, write ID, order, failure order
    fn add(&mut self, op:u32, seen:u32, expected:u32, new:u32, ord:u32, fail:u32) {
        let src = self.id;
        let written = if matches!(op,2|3|7) { self.id += 1; self.id } else { 0 };
        self.rows.push([op,TID.with(Cell::get),src,seen,expected,new,written,ord,fail]);
    }
}

fn code(o: Ordering) -> u32 {
    match o { Ordering::Acquire=>1, Ordering::Release=>2,
        Ordering::Relaxed=>0, _=>panic!("unexpected order") }
}

pub struct Recorded { value: AtomicU32, log: Mutex<Log>, changed: Condvar }
impl Recorded {
    pub const fn new(x:u32) -> Self {
        Self { value: AtomicU32::new(x), log: Mutex::new(Log{id:0,rows:Vec::new()}),
               changed: Condvar::new() }
    }
    pub fn get_mut(&mut self) -> &mut u32 { self.value.get_mut() }
    fn note(&self, op:u32) {
        self.log.lock().unwrap().add(op,0,0,0,0,0);
    }
    fn wait(&self, condition: impl Fn(u32)->bool) {
        let guard = self.log.lock().unwrap();
        drop(self.changed.wait_while(guard, |_| condition(self.value.load(Ordering::Relaxed))).unwrap());
    }
    pub fn load(&self, ord:Ordering) -> u32 {
        let mut l = self.log.lock().unwrap();
        let x = self.value.load(ord);
        l.add(0,x,0,0,code(ord),0);
        x
    }
    pub fn compare_exchange_weak(&self, old:u32, new:u32, ok:Ordering, fail:Ordering)
        -> Result<u32,u32> {
        let mut l = self.log.lock().unwrap();
        let result = self.value.compare_exchange_weak(old,new,ok,fail);
        let (op, x) = match result { Ok(v)=>(2,v),Err(v)=>(1,v) };
        l.add(op,x,old,new,code(ok),code(fail));
        self.changed.notify_all();
        result
    }
    pub fn swap(&self, new:u32, ord:Ordering) -> u32 {
        let mut l = self.log.lock().unwrap();
        let old = self.value.swap(new,ord);
        l.add(if thread::panicking(){7}else{3},old,0,new,code(ord),0);
        self.changed.notify_all();
        old
    }
}

impl OnceState { fn poison(&self) { self.inner.poison(); } }
struct Once { inner: pinned::Once }
impl Once {
    const fn new() -> Self { Self { inner:pinned::Once::new() } }
    fn is_completed(&self) -> bool { self.inner.is_completed() }
    /* FORCE */
}
struct OnceLock<T> {
    once: Once,
    value: UnsafeCell<MaybeUninit<T>>,
    _marker: PhantomData<T>,
}
// The extracted implementation has the upstream Send/Sync bounds. The
// extra observer never grants a data reference or resets completion.
/* BOUNDS */
impl<T> OnceLock<T> {
    /* METHODS */
}
impl<T> Drop for OnceLock<T> {
    fn drop(&mut self) {
        if matches!(self.once.inner.state(),sync::once::OnceExclusiveState::Complete) {
            // SAFETY: exclusive teardown after a successful slot write.
            unsafe { self.value.get_mut().assume_init_drop() };
        }
    }
}

struct Payload {
    words: Vec<u64>,
    base: usize,
    capacity: usize,
    generation: usize,
}
impl Payload {
    fn prepare(input:&[u64]) -> Self {
        let words = native_vm::prepare(input);
        let base = words.as_ptr().addr();
        let capacity = words.capacity();
        assert!(!words.is_empty() && words.len() <= capacity);
        #[cfg(not(miri))]
        let generation = allocation520::live(base, capacity*8);
        #[cfg(miri)]
        let generation = 0;
        println!("CREATE520 {} {generation} {base} {} {capacity} {words:?}", TID.with(Cell::get),words.len());
        Self { words, base, capacity, generation }
    }
    fn check(&self) {
        assert_eq!(self.words.as_ptr().addr(),self.base);
        assert_eq!(self.words.capacity(),self.capacity);
        #[cfg(not(miri))]
        assert_eq!(allocation520::live(self.base,self.capacity*8),self.generation);
    }
}

fn consume(cell:&OnceLock<Payload>, v:&Payload, expected:&[u64]) {
    cell.once.inner.word().note(5);
    v.check();
    assert_eq!(v.words,expected);
    let proof = [1u8,2,3];
    let mut scratch = [0u64;8];
    let p = v.words.as_ptr();
    let words = [proof.as_ptr().addr() as u64,3,p.addr() as u64,expected.len() as u64,
                 0,0,0,0,scratch.as_ptr().addr() as u64,8];
    let answer = bridge514::dispatch(words,&proof,&v.words,[0;4],&mut scratch,|ctx|{
        let frame = std::ptr::from_ref(&*ctx).addr();
        let object = std::ptr::from_ref(&v.words).addr();
        assert_eq!(ctx.program,p);
        assert_eq!(ctx.proof,proof.as_ptr());
        assert_eq!(ctx.proof_len,3);
        assert_eq!(ctx.public,[0;4]);
        assert_eq!(ctx.work_len,8);
        assert_eq!(ctx.work.addr() as u64,words[8]);
        println!("FRAME520 {} {object} {frame} {words:?}", TID.with(Cell::get));
        assert_eq!(ctx.program_len,expected.len());
        // SAFETY: dispatch retains the shared program and exclusive scratch
        // borrows for this synchronous call. No integer is cast to a pointer.
        unsafe {
            assert_eq!(std::slice::from_raw_parts(ctx.program,ctx.program_len),expected);
            assert!(std::slice::from_raw_parts(ctx.work,ctx.work_len).iter().all(|w| *w==0));
            ctx.work.write(520);
        }
        1
    });
    assert_eq!(answer,Some(1));
    assert_eq!(scratch[0],520);
    let copy = v.words.clone();
    assert_eq!(bridge514::dispatch(words,&proof,&copy,[0;4],&mut scratch,|_|panic!("copy")),None);
    v.check();
    assert_eq!(v.words,expected);
    println!("BORROW520 {} {} {} {} {}", TID.with(Cell::get),v.generation,v.base,v.words.len(),v.capacity);
}

fn main() {
    let xs = [9,0,3,9,2,7,5,4,8,6,1,11,10,12,13,9,9,9,u64::MAX];
    let expected = native_vm::prepare(&xs);
    let lock = OnceLock::<Payload>::new();
    TID.with(|t|t.set(1));
    let word = lock.once.inner.word();
    word.note(6);
    assert!(lock.get_or_try_init(|| Err(())).is_err());
    assert!(lock.get().is_none());
    word.note(6);
    let discarded = Cell::new((0usize,0usize));
    let failed = catch_unwind(AssertUnwindSafe(|| {
        let _ = lock.get_or_try_init(|| -> Result<Payload,()> {
            let _retired = Payload::prepare(&xs);
            discarded.set((_retired.generation,_retired.base));
            panic!("intentional pre-publication unwind");
        });
    }));
    assert!(failed.is_err() && lock.get().is_none());
    let (old_id, old_base) = discarded.get();
    #[cfg(not(miri))]
    allocation520::retired(old_id,old_base);
    println!("DISCARD520 {old_id} {old_base}");
    thread::scope(|s| {
        let child = s.spawn(|| {
            TID.with(|t|t.set(2));
            word.wait(|x|x != 1);
            word.note(6);
            let v = lock.get_or_try_init(|| {
                word.wait(|x|x != 5);
                Ok::<_,()>(Payload::prepare(&xs))
            }).unwrap();
            consume(&lock,v,&expected);
        });
        word.note(6);
        assert!(lock.get_or_try_init(|| {
            word.wait(|x|x != 5);
            Err(())
        }).is_err());
        word.wait(|x|x != 1);
        word.note(6);
        let v = lock.get_or_try_init(|| -> Result<Payload,()> {
            panic!("reader reclaimed after queued failure")
        }).unwrap();
        consume(&lock,v,&expected);
        child.join().unwrap();
    });
    TID.with(|t|t.set(3));
    word.note(6);
    let v = lock.get_or_try_init(|| -> Result<Payload,()> { panic!("duplicate") }).unwrap();
    consume(&lock,v,&expected);
    println!("DATA520 {} {xs:?} {:?}",xs.as_ptr().addr(),v.words);
    #[cfg(not(miri))]
    assert_ne!(old_id,v.generation);
    let base = v.base;
    let generation = v.generation;
    let log = word.log.lock().unwrap();
    for row in &log.rows { println!("EVENT520 {row:?}"); }
    drop(log);
    drop(lock);
    #[cfg(not(miri))]
    allocation520::retired(generation,base);
    println!("PASS 520 retry unwind queue publication and teardown {generation} {base}");
}
