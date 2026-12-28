//! Exercise the real prepare function and bridge in a single Miri execution.
//! The Rust callback stands in for assembly and obeys the call's access contract.
mod bridge514;
use std::sync::OnceLock;

fn main() {
    let guest = [9, 0, 3, 9, 2, 7, 5, 4, 8, 6, 1, 11, 10, 12, 13, 9, 9, 9, u64::MAX];
    let expected = native_vm::prepare(&guest);
    let cell = OnceLock::<Vec<u64>>::new();
    std::thread::scope(|scope| {
        let reader = scope.spawn(|| {
            let value = cell.wait();
            invoke(value, &expected);
            (std::ptr::from_ref(value).addr(), value.as_ptr().addr())
        });
        let mut origin = None;
        let v = cell.get_or_init(|| {
            let data = native_vm::prepare(&guest);
            assert!(!data.is_empty());
            origin = Some((data.as_ptr_range().end, data.len(), data.capacity()));
            data
        });
        let (end, len, cap) = origin.unwrap();
        assert_eq!((len, cap), (v.len(), v.capacity()));
        // SAFETY: the vector moved into the cell, retaining its backing allocation.
        // The strictly positive distance excludes the equal-address special case.
        assert_eq!(unsafe { end.offset_from(v.as_ptr()) }, len as isize);
        #[cfg(miri)]
        if std::env::args().nth(1).as_deref() == Some("OTHER_ALLOCATION") {
            let copy = v.clone();
            assert_eq!(copy, *v);
            // Deliberate interpreter-only control across distinct live allocations.
            unsafe { std::hint::black_box(end.offset_from(copy.as_ptr())); }
            panic!("cross-allocation distance survived");
        }
        let warm = cell.get_or_init(|| panic!("unexpected second fill"));
        assert!(std::ptr::eq(v, warm));
        invoke(warm, &expected);
        assert_eq!(reader.join().unwrap(), (std::ptr::from_ref(v).addr(), v.as_ptr().addr()));
        // SAFETY: both shared calls finished and the cell is still live.
        assert_eq!(unsafe { end.offset_from(warm.as_ptr()) }, len as isize);
    });
    println!("PASS 529 nonzero allocation distance and two typed calls");
}

fn invoke(cached: &[u64], expected: &[u64]) {
        let ptr = cached.as_ptr();
        let len = cached.len();
    let proof = [4u8, 9, 7];
    let mut work = [0u64; 8];
    let public = [11, 12, 13, 14];
    let words = [
        proof.as_ptr().addr() as u64, proof.len() as u64,
        ptr.addr() as u64, len as u64, 11, 12, 13, 14,
        work.as_ptr().addr() as u64, work.len() as u64,
    ];
    let result = bridge514::dispatch(words, &proof, cached, public, &mut work, |ctx| {
        assert_eq!(ctx.program, ptr);
        assert_eq!(ctx.program_len, len);
        assert_eq!(ctx.public, public);
        // SAFETY: dispatch reborrows the two live input slices and the exclusive
        // work slice for this synchronous callback. Nothing escapes the call.
        unsafe {
            let input = std::slice::from_raw_parts(ctx.program, ctx.program_len);
            assert_eq!(input, expected);
            assert_eq!(std::slice::from_raw_parts(ctx.proof, ctx.proof_len), proof);
            let out = std::slice::from_raw_parts_mut(ctx.work, ctx.work_len);
            out[7] = input.len() as u64;
        }
        1
    });
    assert_eq!(result, Some(1));
    assert_eq!(work[7], len as u64);
    assert_eq!(cached, &expected);
}
