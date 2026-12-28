//! Cold publication after every reader has been spawned. No shared tracing.
use std::sync::OnceLock;
use std::thread;

const READERS: usize = 8;

fn main() {
    let fixture = std::fs::read("fixtures/actual-guest.prepared.u64le").unwrap();
    assert_eq!(fixture.len(), 8_171_680);
    for round in 0..8 {
        let cache = OnceLock::<Vec<u64>>::new();
        thread::scope(|scope| {
            let readers: Vec<_> = (0..READERS)
                .map(|_| scope.spawn(|| {
                    let mut misses = 0u64;
                    let data = loop {
                        if let Some(data) = cache.get() {
                            break data;
                        }
                        misses += 1;
                        std::hint::spin_loop();
                        if misses % 1024 == 0 {
                            thread::yield_now();
                        }
                    };
                    assert_eq!(data.len() * 8, fixture.len());
                    for (word, bytes) in data.iter().zip(fixture.chunks_exact(8)) {
                        assert_eq!(word.to_le_bytes(), bytes);
                    }
                    (std::ptr::from_ref(data).addr(), data.as_ptr().addr(), misses)
                }))
                .collect();
            let value = cache.get_or_init(|| {
                fixture.chunks_exact(8)
                    .map(|bytes| u64::from_le_bytes(bytes.try_into().unwrap()))
                    .collect()
            });
            let expected = (std::ptr::from_ref(value).addr(), value.as_ptr().addr());
            let mut polled = 0;
            for reader in readers {
                let (slot, base, misses) = reader.join().unwrap();
                assert_eq!((slot, base), expected);
                polled += usize::from(misses > 0);
            }
            println!("round {round} readers {READERS} cold polls by {polled}");
        });
    }
    println!("PASS 528 64 readers checked every word and both addresses");
}
