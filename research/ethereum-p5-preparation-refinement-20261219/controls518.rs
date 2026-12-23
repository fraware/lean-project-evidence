//! Deliberately false specification. The postcondition must be rejected.
//! The fixed nonzero source rules out coincidence with the old value.
#[kani::proof]
#[kani::unwind(15)]
fn stale518() {
    let a = [u64::MAX; 12];
    let mut dst = [0u64; 12];
    let n: usize = kani::any();
    kani::assume(n > 0 && n <= 12);
    unsafe { std::ptr::copy_nonoverlapping(a.as_ptr(), dst.as_mut_ptr(), n); }
    assert!(dst[n-1] == 0);
}

#[kani::proof]
#[kani::unwind(15)]
fn short518() {
    let a = [u64::MAX; 12];
    let mut dst = [0u64; 12];
    let n: usize = kani::any();
    kani::assume(n > 0 && n <= 12);
    unsafe { std::ptr::copy_nonoverlapping(a.as_ptr(), dst.as_mut_ptr(), n-1); }
    assert!(dst[n-1] == a[n-1]);
}
