use std::collections::BTreeMap;

// Quantify over all u64 keys and values on the vacant root path.
#[kani::proof]
#[kani::unwind(6)]
fn vacant() {
    let k: u64 = kani::any();
    let xs: [u64; 5] = kani::any();
    let mut m = BTreeMap::<u64, Vec<u64>>::new();
    let slot = m.entry(k).or_default();
    assert!(slot.is_empty());
    for x in xs { slot.push(x); }
    assert_eq!(slot.len(), 5);
    for i in 0..5 { assert_eq!(slot[i], xs[i]); }
    assert_eq!(m.len(), 1);
    // Drop glue is outside the insertion proof.
    std::mem::forget(m);
}

#[kani::proof]
#[kani::unwind(9)]
fn grow() {
    let words: [u64; 5] = kani::any();
    let mut v = Vec::with_capacity(4);
    for x in words { v.push(x); }
    assert_eq!(v.len(), 5);
    assert!(v.capacity() >= 5);
    for i in 0..5 { assert_eq!(v[i], words[i]); }
}
