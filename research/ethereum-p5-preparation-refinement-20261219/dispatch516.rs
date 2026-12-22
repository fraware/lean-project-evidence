//! Symbolic bridge call. All three logical lengths range independently
//! from zero to four. Model a synchronous callee writing only scratch.
extern crate core;
mod bridge514;

#[kani::proof]
#[kani::unwind(12)]
fn dispatch516() {
    let a: [u8;4] = kani::any();
    let b: [u64;4] = kani::any();
    let public: [u64;4] = kani::any();
    let mut dst = [0u64;4];
    let (n,m,k): (usize,usize,usize) = kani::any();
    kani::assume(n <= 4 && m <= 4 && k <= 4);
    let pa = a.as_ptr();
    let pb = b.as_ptr();
    let pd = dst.as_ptr();
    let canonical = [pa.addr() as u64, n as u64, pb.addr() as u64, m as u64,
                     public[0], public[1], public[2], public[3], pd.addr() as u64, k as u64];
    let mut input = canonical;
    let edit: usize = kani::any();
    kani::assume(edit < 10);
    let mask: u64 = kani::any();
    input[edit] ^= mask;
    let mut called = false;
    let out = bridge514::dispatch(input, &a[..n], &b[..m], public, &mut dst[..k], |ctx| {
        assert!(!called);
        called = true;
        assert!(mask == 0);
        assert!(ctx.proof == pa && ctx.program == pb && ctx.work.cast_const() == pd);
        assert!(ctx.proof_len == n && ctx.program_len == m && ctx.work_len == k);
        assert!(ctx.public == public);
        // SAFETY: the three pointers are used only within their live slice bounds.
        unsafe {
            for i in 0..n { assert!(*ctx.proof.add(i) == a[i]); }
            for i in 0..m { assert!(*ctx.program.add(i) == b[i]); }
            for i in 0..k {
                assert!(*ctx.work.add(i) == 0);
                *ctx.work.add(i) = public[i];
            }
        }
        1
    });
    assert!(called == (mask == 0));
    assert!(out == if called { Some(1) } else { None });
    for i in 0..4 {
        assert!(dst[i] == if called && i < k { public[i] } else { 0 });
    }
}
