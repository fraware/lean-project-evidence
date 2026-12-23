//! Exercise the two extracted operations on sparse initialized storage.
include!("moves517.rs");
use std::cell::Cell;

struct Item<'a> {
    identity: Box<usize>,
    drops: &'a [Cell<usize>; 12],
}

impl Drop for Item<'_> {
    fn drop(&mut self) {
        let count = &self.drops[*self.identity];
        count.set(count.get() + 1);
    }
}

pub fn exercise() {
    for mask in 0u32..256 {
        let counts = std::array::from_fn(|_| Cell::new(0));
        let mut src = [const { MaybeUninit::uninit() }; 8];
        let mut dst = [const { MaybeUninit::uninit() }; 8];
        let mut addresses = [0; 8];
        for i in 0..8 {
            if mask & (1 << i) != 0 {
                let item = Item { identity: Box::new(i), drops: &counts };
                addresses[i] = ptr::from_ref(&*item.identity).addr();
                src[i].write(item);
            }
        }
        // MaybeUninit allows holes. After the move the entire source is retired.
        move_to_slice(&mut src, &mut dst);
        for i in 0..8 {
            let present = mask & (1 << i) != 0;
            if present {
                // SAFETY: this position was initialized before the move.
                let item = unsafe { dst[i].assume_init_read() };
                assert_eq!(*item.identity, i);
                assert_eq!(ptr::from_ref(&*item.identity).addr(), addresses[i]);
                drop(item);
            }
            assert_eq!(counts[i].get(), usize::from(present));
        }
    }

    for at in 0..=11 {
        let counts = std::array::from_fn(|_| Cell::new(0));
        let mut page = [const { MaybeUninit::uninit() }; 12];
        let make = |i| Item { identity: Box::new(i), drops: &counts };
        for (i, slot) in page[..11].iter_mut().enumerate() {
            slot.write(make(i));
        }
        // SAFETY: first 11 initialized, one spare slot, index in 0..=11.
        unsafe { slice_insert(&mut page, at, make(11)) };
        for (j, slot) in page.iter_mut().enumerate() {
            let expected = if j == at { 11 } else if j < at { j } else { j - 1 };
            // SAFETY: insertion initialized the full page. Consume each slot once.
            let item = unsafe { slot.assume_init_read() };
            assert_eq!(*item.identity, expected);
        }
        assert!(counts.iter().all(|c| c.get() == 1));
    }
    eprintln!("PASS 518 sparse moves 256 and owned insertions 12");
}

// Deliberately invalid control. This code never enters the release executable.
#[cfg(miri)]
pub fn invalid_read() {
    let mut src = [MaybeUninit::<u64>::uninit()];
    let mut dst = [MaybeUninit::new(1)];
    move_to_slice(&mut src, &mut dst);
    // Deliberate UB: copying a hole must destroy the previous initialization.
    std::hint::black_box(unsafe { dst[0].assume_init_read() });
}
