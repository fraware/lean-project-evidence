//! Symbolic observations of every legal slot and adjacent frame.
//! Capacity 12 covers both 11 separator slots and 12 edge slots.
include!("moves517.rs");

#[kani::proof]
#[kani::unwind(15)]
fn shift517() {
    let before: [u64; 12] = kani::any();
    let mut page = [MaybeUninit::new(before[0]),MaybeUninit::new(before[1]),MaybeUninit::new(before[2]),MaybeUninit::new(before[3]),MaybeUninit::new(before[4]),MaybeUninit::new(before[5]),MaybeUninit::new(before[6]),MaybeUninit::new(before[7]),MaybeUninit::new(before[8]),MaybeUninit::new(before[9]),MaybeUninit::new(before[10]),MaybeUninit::new(before[11])];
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
    let mut left = [MaybeUninit::new(before[0]),MaybeUninit::new(before[1]),MaybeUninit::new(before[2]),MaybeUninit::new(before[3]),MaybeUninit::new(before[4]),MaybeUninit::new(before[5]),MaybeUninit::new(before[6]),MaybeUninit::new(before[7]),MaybeUninit::new(before[8]),MaybeUninit::new(before[9]),MaybeUninit::new(before[10]),MaybeUninit::new(before[11])];
    let mut right = [MaybeUninit::new(sentinel[0]),MaybeUninit::new(sentinel[1]),MaybeUninit::new(sentinel[2]),MaybeUninit::new(sentinel[3]),MaybeUninit::new(sentinel[4]),MaybeUninit::new(sentinel[5]),MaybeUninit::new(sentinel[6]),MaybeUninit::new(sentinel[7]),MaybeUninit::new(sentinel[8]),MaybeUninit::new(sentinel[9]),MaybeUninit::new(sentinel[10]),MaybeUninit::new(sentinel[11])];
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

#[kani::proof]
#[kani::unwind(15)]
fn map517() {
    let a: [u64;12] = kani::any();
    let j: usize = kani::any();
    kani::assume(j < 12);
    let b = a.map(MaybeUninit::new);
    assert!(unsafe { b[j].assume_init() } == a[j]);
}
