//! Symbolic observations of every legal slot and adjacent frame.
//! Capacity 12 covers both 11 separator slots and 12 edge slots.
include!("moves517.rs");

// All cells start initialized and the imported routines write only
// initialized u64s. Use an initialized backing object, borrowing its
// representation as MaybeUninit only for the actual operation.
unsafe fn slots(a: &mut [u64]) -> &mut [MaybeUninit<u64>] {
    unsafe { std::slice::from_raw_parts_mut(a.as_mut_ptr().cast(), a.len()) }
}

#[kani::proof]
#[kani::unwind(15)]
fn shift517() {
    let before: [u64; 12] = kani::any();
    let mut page = before;
    let len: usize = kani::any();
    let at: usize = kani::any();
    let j: usize = kani::any();
    let val: u64 = kani::any();
    kani::assume(len < 12 && at <= len && j < 12);
    // SAFETY: the live prefix ends at len, the spare slot is writable.
    unsafe { slice_insert(slots(&mut page[..len+1]), at, val); }
    let expected = if j == at { val } else if at < j && j <= len {
        before[j-1]
    } else { before[j] };
    // All slots, including frame sentinels, started initialized.
    assert!(page[j] == expected);
}

#[kani::proof]
#[kani::unwind(15)]
fn transfer517() {
    let before: [u64; 12] = kani::any();
    let sentinel: [u64; 12] = kani::any();
    let mut left = before;
    let mut right = sentinel;
    let (lo,hi,j): (usize,usize,usize) = kani::any();
    kani::assume(lo <= hi && hi <= 12 && j < 12);
    unsafe { move_to_slice(slots(&mut left[lo..hi]), slots(&mut right[..hi-lo])); }
    let expected = if j < hi-lo { before[lo+j] } else { sentinel[j] };
    // Source slots in the moved range are logically dead.
    assert!(right[j] == expected);
    if j < lo || j >= hi {
        assert!(left[j] == before[j]);
    }
}

#[kani::proof]
#[kani::unwind(15)]
fn single517() {
    let a: u64 = kani::any();
    let mut dst = [0u64;2];
    let mut src = [0u64,a];
    unsafe { move_to_slice(slots(&mut src[1..]),slots(&mut dst[..1])); }
    assert!(dst[0]==a);
}
#[kani::proof]
#[kani::unwind(15)]
fn direct517() {
    let a: [u64;12] = kani::any();
    let mut dst = [0u64;12];
    let n: usize = kani::any();
    kani::assume(n>0 && n<=12);
    unsafe { ptr::copy_nonoverlapping(a.as_ptr(),dst.as_mut_ptr(),n); }
    assert!(dst[n-1]==a[n-1]);
}
