// Scripted single-thread environment. A private initialized u32 stands
// in for other threads' payloads. This replay checks control only.
use std::collections::VecDeque;
use std::cell::RefCell;
type Row = [u32;9];
thread_local! { static SCRIPT: RefCell<VecDeque<Row>> = RefCell::default(); }
fn peek() -> Option<u32> { SCRIPT.with(|s| s.borrow().front().map(|r| r[0])) }
fn take() -> Row { SCRIPT.with(|s| s.borrow_mut().pop_front().expect("short script")) }
fn code(o: Ordering) -> u32 {
    match o { Ordering::Acquire=>1, Ordering::Release=>2,
        Ordering::Relaxed=>0, _=>panic!("unsupported ordering") }
}
pub struct Recorded(u32);
impl Recorded {
    pub const fn new(x:u32) -> Self { Self(x) }
    pub fn get_mut(&mut self) -> &mut u32 { &mut self.0 }
    fn note(&self, op:u32) { assert_eq!(take()[0],op); }
    pub fn load(&self, ord:Ordering) -> u32 {
        let r = take();
        assert_eq!((r[0],r[7]),(0,code(ord)));
        r[3]
    }
    pub fn compare_exchange_weak(&self, old:u32, next:u32, ok:Ordering, fail:Ordering)
        -> Result<u32,u32> {
        let r = take();
        assert_eq!((r[4],r[5],r[7],r[8]),(old,next,code(ok),code(fail)));
        match r[0] {
            1 => Err(r[3]),
            2 => { assert_eq!(r[3],old); Ok(old) }
            _ => panic!("missing CAS")
        }
    }
    pub fn swap(&self, next:u32, ord:Ordering) -> u32 {
        let r = take();
        assert_eq!((r[0],r[5],r[7]),(if thread::panicking(){7}else{3},next,code(ord)));
        r[3]
    }
}

fn main() {
    let path = std::env::args().nth(1).unwrap();
    let data = std::fs::read_to_string(path).unwrap();
    let rows: Vec<Row> = data.lines().filter_map(|s| s.strip_prefix("EVENT520 ["))
        .map(|s| s.strip_suffix(']').unwrap().split(", ")
            .map(|v| v.parse().unwrap()).collect::<Vec<_>>().try_into().unwrap()).collect();
    assert!(rows.iter().all(|r| (1..=3).contains(&r[1])));
    struct Expected;
    for tid in 1..=3 {
        SCRIPT.with(|s| s.borrow_mut().extend(rows.iter().filter(|r|r[1]==tid).copied()));
        let mut cell = OnceLock::<u32>::new();
        cell.value.get_mut().write(0);
        let mut attempts = 0;
        while peek().is_some() {
            if peek()==Some(0) {
                assert!(cell.get().is_none());
                continue;
            }
            cell.once.inner.word().note(6);
            attempts+=1;
            let res=catch_unwind(AssertUnwindSafe(||cell.get_or_try_init(|| {
                match (tid,attempts) {
                    (1,1)|(1,3)=>Err(()),
                    (1,2)=>std::panic::resume_unwind(Box::new(Expected)),
                    (2,1)=>Ok(1),
                    _=>panic!("unexpected initializer"),
                }
            })));
            match (tid,attempts,res) {
                (1,1|3,Ok(Err(())))=>(),
                (1,2,Err(e)) if e.is::<Expected>()=>(),
                (1,4,Ok(Ok(_)))|(2|3,1,Ok(Ok(_)))=>cell.once.inner.word().note(5),
                _=>panic!("wrong outcome"),
            }
        }
        assert_eq!(attempts,if tid==1 {4}else{1});
    }
    println!("PASS 522 replay {} events",rows.len());
}
