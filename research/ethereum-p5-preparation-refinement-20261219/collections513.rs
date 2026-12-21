use std::collections::BTreeMap;

// Quantify over all u64 keys and values on the vacant root path.
#[kani::proof]
#[kani::unwind(2)]
fn vacant() {
    let k: u64 = kani::any();
    let x: u64 = kani::any();
    let mut m = BTreeMap::<u64, Vec<u64>>::new();
    let slot = m.entry(k).or_default();
    assert!(slot.is_empty());
    slot.push(x);
    assert_eq!(slot.len(), 1);
    assert_eq!(slot[0], x);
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



#[kani::proof]
#[kani::unwind(2)]
fn selected() {
    let a: u64 = kani::any();
    let b: u64 = kani::any();
    let mut m = BTreeMap::<u64, Vec<u64>>::new();
    m.entry(a).or_default().push(0);
    let at = m.entry(b).or_default();
    assert_eq!(at.len(), if a == b {1} else {0});
    at.push(1);
    if a == b { assert_eq!(at[0],0); assert_eq!(at[1],1); }
    else { assert_eq!(at[0],1); }
    assert_eq!(m.len(), if a == b {1} else {2});
    std::mem::forget(m);
}

#[kani::proof]
#[kani::unwind(2)]
fn entries() {
    let a: u64 = kani::any();
    let b: u64 = kani::any();
    let mut m = BTreeMap::<u64, Vec<u64>>::new();
    m.entry(a).or_default().push(0);
    m.entry(b).or_default().push(1);
    assert_eq!(m.len(), if a == b {1} else {2});
    let xs = m.get(&a).unwrap();
    assert_eq!(xs.len(), if a == b {2} else {1});
    assert_eq!(xs[0],0);
    if a == b { assert_eq!(xs[1],1); }
    else { let ys = m.get(&b).unwrap(); assert_eq!(ys.len(),1); assert_eq!(ys[0],1); }
    // Only the update and lookup path is in scope. No destructor proof.
    std::mem::forget(m);
}

