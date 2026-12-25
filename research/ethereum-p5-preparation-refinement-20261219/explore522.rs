// Input digits select success (9) or a returned value. Defaults close
// the path by observing COMPLETE. No generated script encodes a PC.
use std::cell::RefCell;
use std::collections::BTreeSet;
struct Environment {
    input: std::collections::VecDeque<u32>,
    rows: Vec<[u32;6]>,
    queued: bool,
}
thread_local! { static ENV: RefCell<Environment> = RefCell::new(Environment{
    input: Default::default(), rows: Vec::new(), queued: false
}); }
fn emit(row:[u32;6]) { ENV.with(|e| e.borrow_mut().rows.push(row)); }
fn response() -> u32 {
    ENV.with(|e| e.borrow_mut().input.pop_front().unwrap_or(0))
}
fn order(o:Ordering)->u32 {
    match o { Ordering::Acquire=>1, Ordering::Release=>2,
        Ordering::Relaxed=>0, _=>panic!("unsupported ordering") }
}
pub struct Recorded(u32);
impl Recorded {
    pub const fn new(x:u32)->Self { Self(x) }
    pub fn get_mut(&mut self)->&mut u32 { &mut self.0 }
    fn note(&self,op:u32) { emit([op,0,0,0,0,0]); }
    pub fn load(&self,ord:Ordering)->u32 {
        let done=ENV.with(|e|e.borrow().rows.iter().any(|r|matches!(r[0],0|1) && r[1]==0 || r[0]==3 && r[3]==0));
        let v=if done {0} else {response()};
        let seen=if v==9 {0} else {v};
        emit([0,seen,0,0,order(ord),0]);
        seen
    }
    pub fn compare_exchange_weak(&self,old:u32,next:u32,ok:Ordering,fail:Ordering)
        -> Result<u32,u32> {
        let v=response();
        let won=v==9;
        let x=if won {old} else {v};
        emit([if won {2}else{1},x,old,next,order(ok),order(fail)]);
        if won {Ok(x)} else {Err(x)}
    }
    pub fn swap(&self,next:u32,ord:Ordering)->u32 {
        let old=ENV.with(|e|if e.borrow().queued {5} else {1});
        emit([if thread::panicking(){7}else{3},old,0,next,order(ord),0]);
        old
    }
}
struct Interrupted;
fn observe(digits:[u32;5], mode:u32, queued:bool) -> Vec<[u32;6]> {
    ENV.with(|e| *e.borrow_mut()=Environment{input:digits.into(),rows:Vec::new(),queued});
    let mut lock=OnceLock::<u32>::new();
    lock.value.get_mut().write(0);
    lock.once.inner.word().note(6);
    let r=catch_unwind(AssertUnwindSafe(|| lock.get_or_try_init(|| match mode {
        0=>Ok(1),
        1=>Err(()),
        _=>std::panic::resume_unwind(Box::new(Interrupted)),
    })));
    match r {
        Ok(Ok(_))=>lock.once.inner.word().note(5),
        Ok(Err(_))=>assert_eq!(mode,1),
        Err(e) if e.is::<Interrupted>()=>assert_eq!(mode,2),
        Err(e)=>std::panic::resume_unwind(e),
    }
    ENV.with(|e|std::mem::take(&mut e.borrow_mut().rows))
}
fn main() {
    // All five reachable words at each of the three opening loads,
    // followed by two scripted responses. Finish later reads with zero.
    let mut unique=BTreeSet::new();
    let states=[0,1,2,3,5];
    let choices=[0,1,2,3,5,9];
    for a in states { for b in states { for c in states {
        for d in choices { for e in choices {
            for mode in 0..3 { for queued in [false,true] {
                unique.insert(observe([a,b,c,d,e],mode,queued));
            }}
        }}
    }}}
    for path in unique {
        let row:Vec<_>=path.into_iter().flatten().map(|n|n.to_string()).collect();
        println!("{}",row.join(" "));
    }
}
