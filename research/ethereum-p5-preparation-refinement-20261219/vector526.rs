// Appended to the replay crate after renaming its original main.
fn script(values: &[u32]) {
    ENV.with(|e| *e.borrow_mut() = Environment {
        input: values.iter().copied().collect(),
        rows: Vec::new(),
        queued: false,
    });
}

fn effects() -> Vec<u32> {
    ENV.with(|e| e.borrow().rows.iter().map(|r| r[0]).collect())
}

fn main() {
    // Keep all original scalar code reachable for the warning gate.
    if std::env::args().nth(1).as_deref() == Some("scalar") {
        return scalar_main();
    }
    let bytes = std::fs::read("fixtures/actual-guest.prepared.u64le").unwrap();
    assert_eq!(bytes.len(), 8 * 1_021_460);
    for n in [1, 2, 31, 32, 33, 4097, 1_021_460] {
        let lock = OnceLock::<Vec<u64>>::new();
        let slot = lock.value.get().cast::<Vec<u64>>();
        script(&[3, 3, 3, 9]);
        let result = lock.get_or_try_init(|| Err(73_u32));
        assert_eq!(result, Err(73));
        assert_eq!(effects(), [0, 0, 0, 2, 3]);
        script(&[2, 2, 2, 9]);
        let failed = catch_unwind(AssertUnwindSafe(|| {
            lock.get_or_try_init::<_, ()>(|| std::panic::resume_unwind(Box::new(Interrupted)))
        }));
        assert!(failed.unwrap_err().is::<Interrupted>());
        assert_eq!(effects(), [0, 0, 0, 2, 7]);

        let make = || {
            if n == 1_021_460 {
                bytes.chunks_exact(8)
                    .map(|w| u64::from_le_bytes(w.try_into().unwrap()))
                    .collect::<Vec<_>>()
            } else {
                (0..n).map(|i: u64| i.wrapping_mul(65537)).collect::<Vec<_>>()
            }
        };
        let payload = make();
        let ptr = payload.as_ptr();
        let cap = payload.capacity();
        script(&[2, 2, 2, 9]);
        let value = lock.get_or_try_init(move || Ok::<_, ()>(payload)).unwrap();
        assert!(std::ptr::eq(value, slot));
        assert_eq!((value.as_ptr(), value.capacity()), (ptr, cap));
        assert_eq!(*value, make());
        assert_eq!(effects().iter().filter(|&&op| op == 4).count(), 1);
        script(&[0]);
        let hit = lock.get_or_try_init::<_, ()>(|| panic!("second invocation")).unwrap();
        assert!(std::ptr::eq(hit, value));
        assert_eq!(hit.as_ptr(), ptr);
        // Replay has no Drop impl. Recover the initialized payload once.
        let restored = unsafe { lock.value.into_inner().assume_init() };
        assert_eq!(restored.as_ptr(), ptr);

        let real = std::sync::OnceLock::new();
        let moved = real.get_or_init(|| restored);
        assert_eq!(moved.as_ptr(), ptr);
        std::thread::scope(|scope| {
            for _ in 0..8 {
                scope.spawn(|| {
                    let observed = real.get_or_init(|| panic!("unexpected initializer"));
                    assert!(std::ptr::eq(moved, observed));
                    assert_eq!(observed.as_ptr(), moved.as_ptr());
                    assert_eq!(*observed, make());
                });
            }
        });
        if n == 1_021_460 {
            let serialized: Vec<u8> = moved.iter().flat_map(|x| x.to_le_bytes()).collect();
            assert_eq!(serialized, bytes);
            println!("PASS 526 canonical payload {} bytes", serialized.len());
        }
        let copy = moved.clone();
        assert_eq!(copy, *moved);
        assert_ne!(copy.as_ptr(), moved.as_ptr());
        println!("PASS 526 Vec n={n} error unwind retry hit readers=8 distinct-copy");
    }
}
