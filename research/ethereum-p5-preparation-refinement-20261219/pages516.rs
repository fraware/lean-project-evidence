#![feature(audit516, allocator_ext, btreemap_alloc)]
//! Exercise unmodified insertion paths while observing pages after every update.
use std::collections::{BTreeMap, BTreeSet};

use std::alloc::{AllocError, Allocator, Global, Layout};
use std::cell::RefCell;
use std::io::Write;
use std::ptr::NonNull;

#[derive(Default)]
struct Pages {
    live: BTreeMap<usize, Layout>,
    frees: usize,
}

#[derive(Clone, Copy)]
struct Tracked<'a>(&'a RefCell<Pages>);

// SAFETY: Global owns every allocation. Copies share the same accounting
// ledger and forward the identical layout and pointer to Global.
unsafe impl Allocator for Tracked<'_> {
    fn allocate(&self, layout: Layout) -> Result<NonNull<[u8]>, AllocError> {
        let block = Global.allocate(layout)?;
        let addr = block.cast::<u8>().as_ptr().addr();
        assert!(self.0.borrow_mut().live.insert(addr, layout).is_none());
        Ok(block)
    }

    unsafe fn deallocate(&self, ptr: NonNull<u8>, layout: Layout) {
        let mut pages = self.0.borrow_mut();
        assert_eq!(pages.live.remove(&ptr.as_ptr().addr()), Some(layout));
        pages.frees += 1;
        // SAFETY: this is the exact block returned by Global above.
        unsafe { Global.deallocate(ptr,layout); }
    }
}

fn main() {
    let mut shapes = std::io::BufWriter::new(std::fs::File::create("shapes.txt").unwrap());
    for mode in 0..3 {
        let tracker = RefCell::new(Pages::default());
        let allocator = Tracked(&tracker);
        let mut m = BTreeMap::<u64,Vec<u64>,_>::new_in(&allocator);
        let mut nodes = BTreeSet::new();
        let mut payloads = vec![None; 1024];
        let mut reference = vec![Vec::new(); 1024];
        let mut height = 0;
        let mut cascades = 0;
        for i in 0..2048_u64 {
            let key = match mode { 0 => i%1024, 1 => 1023-i%1024, _ => (i*397)%1024 };
            let slot = key as usize;
            m.entry(key+1).or_default().push(i);
            reference[slot].push(i);
            let pages = m.pages516();
            height = height.max(pages[0].1);
            let now: BTreeSet<_> = pages.iter().map(|&(addr,h,_)| (addr,h)).collect();
            assert_eq!(pages.len(), now.len());
            assert_eq!(pages.len(), pages.iter().map(|p| p.0).collect::<BTreeSet<_>>().len());
            assert!(nodes.is_subset(&now));
            if now.len() > nodes.len()+1 { cascades += 1; }
            if i>=1024 { assert_eq!(nodes,now); }
            let record = tracker.borrow();
            assert_eq!(record.frees,0);
            assert_eq!(record.live.len(),pages.len());
            for &(addr,_,_) in &pages { assert!(record.live.contains_key(&addr)); }
            for &(_,_,n) in &pages { write!(shapes,"{n},").unwrap(); }
            writeln!(shapes).unwrap();
            nodes = now;
            assert_eq!(m.len(), (i+1).min(1024) as usize);
            let mut last = 0;
            for (kr,v) in &m {
                let k = *kr;
                let kp = std::ptr::from_ref(kr).addr();
                let vp = std::ptr::from_ref(v).addr();
                let (&start,layout) = record.live.range(..=kp).next_back().unwrap();
                assert!(kp+8 <= start+layout.size());
                assert!(vp>=start && vp+std::mem::size_of_val(v) <= start+layout.size());
                assert!(k > last);
                last = k;
                let j = (k-1) as usize;
                assert_eq!(v, &reference[j]);
                let token = (v.as_ptr().addr(),v.capacity());
                if j != slot { assert_eq!(payloads[j],Some(token)); }
                payloads[j] = Some(token);
            }
        }
        drop(m);
        assert!(tracker.borrow().live.is_empty());
        assert_eq!(tracker.borrow().frees,nodes.len());
        assert!(height >= 2 && cascades >= 2);
        println!("PASS 516 mode={mode} height={height} nodes={} multiple_growth={cascades}",nodes.len());
    }
    shapes.flush().unwrap();
}
