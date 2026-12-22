//! Symbolic observations of every legal slot and adjacent frame.
//! Capacity 12 covers both 11 separator slots and 12 edge slots.
include!("moves517.rs");

fn shift517() {
    let before: [u64; 12] = [72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076673,72340172838076672,72340172838109441,72340172838076673];
    let mut page = before.map(MaybeUninit::new);
    let len: usize = 9;
    let at: usize = 2;
    let j: usize = 9;
    let val: u64 = 18446744073709551615;
    assert!(len < 12 && at <= len && j < 12);
    // SAFETY: the live prefix ends at len, the spare slot is writable.
    unsafe { slice_insert(&mut page[..len+1], at, val); }
    let expected = if j == at { val } else if at < j && j <= len {
        before[j-1]
    } else { before[j] };
    // All slots, including frame sentinels, started initialized.
    assert!(unsafe { page[j].assume_init() } == expected);
}

fn transfer517() {
    let before: [u64; 12] = [18446744073709551098,18446744073709551090,18446744073709551098,18446744073709551090,18446744073709551098,18446744073709551098,18446744073709551098,18446744073709551098,18446744073709551098,18446744073709551098,18446744073709551098,18446744073709551098];
    let sentinel: [u64; 12] = [18446744073709551096,18446744073709551064,18446744073709551096,18446744073709551064,18446744073709551096,18446744073709551096,18446744073709551096,18446744073709551096,18446744073709551096,18446744073709551096,18446744073709551096,18446744073709551088];
    let mut left = before.map(MaybeUninit::new);
    let mut right = sentinel.map(MaybeUninit::new);
    let (lo,hi,j): (usize,usize,usize) = (0,6,5);
    assert!(lo <= hi && hi <= 12 && j < 12);
    move_to_slice(&mut left[lo..hi], &mut right[..hi-lo]);
    let expected = if j < hi-lo { before[lo+j] } else { sentinel[j] };
    // Source slots in the moved range are logically dead.
    assert!(unsafe { right[j].assume_init() } == expected);
    if j < lo || j >= hi {
        assert!(unsafe { left[j].assume_init() } == before[j]);
    }
}

fn main() { shift517(); transfer517();
    let a = [u64::MAX; 12];
    let mut dst = [0u64; 12];
    unsafe { ptr::copy_nonoverlapping(a.as_ptr(),dst.as_mut_ptr(),7); }
    assert_eq!(dst[6],a[6]); println!("PASS 517 native replay two prior inputs and minimal raw-copy witness"); }
