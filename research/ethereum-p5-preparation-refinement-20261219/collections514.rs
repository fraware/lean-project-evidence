use std::collections::{BTreeMap, btree_map::Entry};

// Occupied arm of Entry::or_default, with the real std entry lookup.
#[kani::proof]
#[kani::unwind(2)]
fn occupied() {
    let k: u64 = kani::any();
    let x: u64 = kani::any();
    let y: u64 = kani::any();
    let mut m = BTreeMap::<u64, Vec<u64>>::new();
    m.entry(k).or_default().push(x);
    match m.entry(k) {
        Entry::Occupied(e) => {
            assert_eq!(*e.key(), k);
            let at = e.into_mut();
            at.push(y);
            assert_eq!(at.len(), 2);
            assert_eq!(at[0], x);
            assert_eq!(at[1], y);
        }
        Entry::Vacant(_) => panic!("missing existing key"),
    }
    assert_eq!(m.len(), 1);
    std::mem::forget(m);
}

// Isolate the operation following a successful exclusive borrow.
// The other vector represents an arbitrary disjoint payload of length two.
#[kani::proof]
#[kani::unwind(9)]
fn frame() {
    let xs: [u64; 5] = kani::any();
    let ys: [u64; 2] = kani::any();
    let mut at = Vec::with_capacity(4);
    for i in 0..4 { at.push(xs[i]); }
    let other = vec![ys[0], ys[1]];
    let base = other.as_ptr();
    at.push(xs[4]);
    assert_eq!(at.len(), 5);
    for i in 0..5 { assert_eq!(at[i], xs[i]); }
    assert_eq!(other.as_ptr(), base);
    assert_eq!(other.len(), 2);
    assert_eq!(other[0], ys[0]);
    assert_eq!(other[1], ys[1]);
}
