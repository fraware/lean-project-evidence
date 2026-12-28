//! Exercise the real prepare function and bridge in a single Miri execution.
//! The Rust callback stands in for assembly and obeys the call's access contract.
mod bridge514;
use std::sync::OnceLock;

fn main() {
    let bad = std::env::args().nth(1).as_deref() == Some("NO_PROVENANCE");
    let guest = [9, 0, 3, 9, 2, 7, 5, 4, 8, 6, 1, 11, 10, 12, 13, 9, 9, 9, u64::MAX];
    let expected = native_vm::prepare(&guest);
    let cell = OnceLock::new();
    let mut origin = None;
    let v = cell.get_or_init(|| {
        let v = native_vm::prepare(&guest);
        assert!(!v.is_empty());
        origin = Some((v.as_ptr(), v.len(), v.capacity()));
        v
    });
    let (ptr, len, cap) = origin.unwrap();
    for cached in [v, cell.get_or_init(|| panic!("unexpected second fill"))] {
        assert!(std::ptr::eq(v, cached));
        assert_eq!((cached.as_ptr(), cached.len(), cached.capacity()), (ptr, len, cap));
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
            if bad {
                // Deliberately invalid interpreter control. Never run on hardware.
                #[cfg(miri)]
                unsafe {
                    std::hint::black_box(std::ptr::without_provenance::<u64>(ptr.addr()).read());
                }
                panic!("negative control reached fallback");
            }
            // SAFETY: dispatch reborrows the two live input slices and the exclusive
            // work slice for this synchronous callback. Nothing escapes the call.
            unsafe {
                let input = std::slice::from_raw_parts(ctx.program, ctx.program_len);
                assert_eq!(input, expected.as_slice());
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
    println!("PASS 528 typed cold and warm borrows");
}
