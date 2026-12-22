//! Symbolic observations of every legal slot and adjacent frame.
//! Capacity 12 covers both 11 separator slots and 12 edge slots.
include!("moves517.rs");

#[kani::proof]
#[kani::unwind(15)]
fn shift517() {
    let before: [u64; 12] = kani::any();
    let mut page = before.map(MaybeUninit::new);
    let len: usize = kani::any();
    let at: usize = kani::any();
    let j: usize = kani::any();
    let val: u64 = kani::any();
    kani::assume(len < 12 && at <= len && j < 12);
    // SAFETY: the live prefix ends at len, the spare slot is writable.
    unsafe { slice_insert(&mut page[..len+1], at, val); }
    let expected = if j == at { val } else if at < j && j <= len {
        before[j-1]
    } else { before[j] };
    // All slots, including frame sentinels, started initialized.
    assert!(unsafe { page[j].assume_init() } == expected);
}

#[kani::proof]
#[kani::unwind(15)]
fn transfer517() {
    let before: [u64; 12] = kani::any();
    let sentinel: [u64; 12] = kani::any();
    let mut left = before.map(MaybeUninit::new);
    let mut right = sentinel.map(MaybeUninit::new);
    let (lo,hi,j): (usize,usize,usize) = kani::any();
    kani::assume(lo <= hi && hi <= 12 && j < 12);
    move_to_slice(&mut left[lo..hi], &mut right[..hi-lo]);
    let expected = if j < hi-lo { before[lo+j] } else { sentinel[j] };
    // Source slots in the moved range are logically dead.
    assert!(unsafe { right[j].assume_init() } == expected);
    if j < lo || j >= hi {
        assert!(unsafe { left[j].assume_init() } == before[j]);
    }
}
