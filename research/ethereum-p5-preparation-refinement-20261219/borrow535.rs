//! Run the archived audit wrapper and typed dispatch on initialized Rust storage.
//! Build beside the pinned audit512.rs and bridge514.rs sources.
mod audit512;
mod bridge514;
use std::alloc::System;
use std::sync::OnceLock;

#[global_allocator]
static HEAP: audit512::Audit<System> = audit512::Audit(System);
const CAP: usize = 1_150_976;
const SIZE: usize = 8 * CAP;

fn generation(base: usize) -> usize {
    audit512::lpe_generation_512(base, SIZE)
}

fn main() {
    let source = std::fs::read("allocated").unwrap();
    let proof = std::fs::read("proof.0.bin").unwrap();
    assert_eq!(source.len(), 8 * 1_021_460);
    let mut previous = 0;
    for _ in 0..3 {
        let cache = OnceLock::new();
        let data = cache.get_or_init(|| {
            let mut v = Vec::with_capacity(CAP);
            v.extend(source.chunks_exact(8).map(|w| u64::from_le_bytes(w.try_into().unwrap())));
            v
        });
        assert_eq!(data.capacity(), CAP);
        let base = data.as_ptr().addr();
        let id = generation(base);
        assert!(id > previous && id <= 256);
        assert_eq!(base % 4096, 0);
        assert_eq!(generation(base + 8), 0);
        assert_eq!(audit512::lpe_generation_512(base, SIZE - 8), 0);
        std::thread::scope(|scope| {
            for _ in 0..4 {
                scope.spawn(|| {
                    let v = cache.get_or_init(|| panic!("unexpected reinitialization"));
                    assert!(std::ptr::eq(v, data));
                    let mut work = vec![0_u64; 100196];
                    let w = work.as_ptr().addr();
                    let loan = audit512::scratch_id(w, work.len()*8);
                    let words = [proof.as_ptr().addr() as u64, proof.len() as u64, base as u64,
                        v.len() as u64, 0, 0, 0, 0, w as u64, work.len() as u64];
                    for j in 0..words.len() {
                        let mut wrong = words;
                        wrong[j] ^= 1;
                        assert!(bridge514::dispatch(wrong, &proof, v, [0;4], &mut work,
                            |_| panic!("unexpected callback")).is_none());
                    }
                    let received = bridge514::dispatch(words, &proof, v, [0;4], &mut work, |ctx| {
                        assert_eq!(generation(ctx.program.addr()), id);
                        // SAFETY: dispatch receives these live slices. Use only their
                        // initialized extents and never dereference an integer address.
                        let slice = unsafe { std::slice::from_raw_parts(ctx.program, ctx.program_len) };
                        assert_eq!(slice, v.as_slice());
                        assert_eq!(ctx.work_len, 100196);
                        // SAFETY: work is uniquely borrowed for this callback.
                        unsafe { *ctx.work = id as u64 };
                        1
                    });
                    assert_eq!(received, Some(1));
                    assert_eq!(work[0], id as u64);
                    assert_eq!(audit512::scratch_id(w, work.len()*8), loan);
                    assert_eq!(generation(base), id);
                });
            }
        });
        drop(cache);
        assert_eq!(generation(base), 0);
        previous = id;
    }
    println!("PASS 535 three lifetimes, 12 callbacks, 120 rejected records");
}
