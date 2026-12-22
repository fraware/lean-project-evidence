//! Actual Vec movement and live borrowed calls. Run under both Miri alias models.
use std::sync::{OnceLock,atomic::{AtomicUsize,Ordering}};

mod ops {
    include!("moves517.rs");
    include!("split517.rs");

    pub fn exercise() {
        for edge in 0..=CAPACITY {
            let mut left = [const { MaybeUninit::<Vec<u64>>::uninit() }; CAPACITY];
            let mut right = [const { MaybeUninit::<Vec<u64>>::uninit() }; CAPACITY];
            let mut origins = Vec::new();
            for (i,slot) in left.iter_mut().enumerate() {
                let v = vec![i as u64, 517];
                origins.push(v.as_ptr());
                slot.write(v);
            }
            let incoming = vec![CAPACITY as u64, 517];
            origins.insert(edge, incoming.as_ptr());
            let (pivot,side) = splitpoint(edge);
            let mut nl = pivot;
            let mut nr = CAPACITY - pivot - 1;
            // SAFETY: all left slots were initialized. Move the separator
            // once, then transfer ownership of its disjoint suffix.
            let middle = unsafe { left[pivot].assume_init_read() };
            move_to_slice(&mut left[pivot+1..], &mut right[..nr]);
            // SAFETY: each insertion uses a live prefix and one spare slot.
            // Bytes outside the new active prefixes are never read or dropped.
            match side {
                LeftOrRight::Left(i) => {
                    assert!(i <= nl && nl < CAPACITY);
                    nl += 1;
                    unsafe { slice_insert(&mut left[..nl], i, incoming); }
                }
                LeftOrRight::Right(i) => {
                    assert!(i <= nr && nr < CAPACITY);
                    nr += 1;
                    unsafe { slice_insert(&mut right[..nr], i, incoming); }
                }
            }
            assert!(nl >= 5 && nr >= 5 && nl+nr == CAPACITY);
            // SAFETY: move each initialized element exactly once into the
            // result owner. MaybeUninit drops no stale bytes on exit.
            let mut out = Vec::new();
            for slot in &left[..nl] { out.push(unsafe { slot.assume_init_read() }); }
            out.push(middle);
            for slot in &right[..nr] { out.push(unsafe { slot.assume_init_read() }); }
            for (j,v) in out.iter().enumerate() {
                let original = if j == edge { CAPACITY } else { j - usize::from(j > edge) };
                assert_eq!(v.as_slice(), &[original as u64,517]);
                assert_eq!(v.as_ptr(),origins[j]);
            }
        }
    }
}

pub fn exercise(xs: &[u64]) {
    ops::exercise();
    let cell = OnceLock::new();
    let writes = AtomicUsize::new(0);
    let invoke = || {
        let v = cell.get_or_init(|| {
            writes.fetch_add(1,Ordering::Relaxed);
            native_vm::prepare(xs)
        });
        let ptr = v.as_ptr();
        super::roundtrip(v);
        assert!(std::ptr::eq(cell.get().unwrap(),v));
        assert_eq!(v.as_ptr(),ptr);
        ptr.addr()
    };
    std::thread::scope(|scope| {
        let reader = scope.spawn(invoke);
        let addr = invoke();
        assert_eq!(reader.join().unwrap(),addr);
        assert_eq!(invoke(),addr);
    });
    assert_eq!(writes.load(Ordering::Relaxed),1);
    let owned = cell.into_inner().unwrap();
    assert_eq!(owned,native_vm::prepare(xs));
    drop(owned);
    eprintln!("PASS 517 twelve Vec splits, one preparation, three synchronous calls and teardown");
}
