mod bridge514;
mod audit;
#[global_allocator]
static HEAP: audit::Audit<std::alloc::System> = audit::Audit(std::alloc::System);

fn ticket(v: &Vec<u64>) -> usize {
    let id = audit::lpe_generation_512(v.as_ptr().addr(), v.capacity() * 8);
    assert_ne!(id, 0);
    id
}

fn checked(barrier: &std::sync::Barrier, begin: usize, v: &Vec<u64>, expected: &[u64]) -> usize {
    let before = ticket(v);
    audit::event(before, v.as_ptr().addr(), begin);
    barrier.wait();
    invoke(v, expected);
    audit::event(ticket(v), v.as_ptr().addr(), begin+1);
    assert_eq!(ticket(v), before);
    before
}

// The extracted slice omits Drop. Reclaim its initialized value under exclusive access.
impl<T> Drop for OnceLock<T> {
    fn drop(&mut self) {
        if self.initialized() {
            // SAFETY: this harness has no reset and publishes only fully initialized T.
            unsafe { self.value.get_mut().assume_init_drop(); }
        }
    }
}

fn main() {
    let guest = [9, 0, 3, 9, 2, 7, 5, 4, 8, 6, 1, 11, 10, 12, 13, 9, 9, 9, u64::MAX];
    let expected = native_vm::prepare(&guest);
    if std::env::args().nth(1).as_deref() == Some("SIZE") {
        println!("{}", expected.capacity() * 8);
        return;
    }
    let cell = OnceLock::<Vec<u64>>::new();
    let barrier = std::sync::Barrier::new(2);
    let mut origin = None;
    let v = cell.get_or_try_init::<_, ()>(|| {
        let data = native_vm::prepare(&guest);
        origin = Some((ticket(&data), data.as_ptr_range().end));
        Ok(data)
    }).unwrap();
    let (id, end) = origin.unwrap();
    let left = finish_log();
    // Spawn after publication. This experiment targets overlapping calls,
    // not unsynchronized publication. The other test samples the race.
    let right = thread::scope(|scope| {
        let reader = scope.spawn(|| {
            let value = cell.get().unwrap();
            assert!(std::ptr::eq(v, value));
            assert_eq!(id, checked(&barrier, 1, value, &expected));
            finish_log()
        });
        assert_eq!(id, checked(&barrier, 3, v, &expected));
        reader.join().unwrap()
    });
    // SAFETY: positive displacement within the original vector allocation.
    assert!(!v.is_empty());
    assert_eq!(unsafe { end.offset_from(v.as_ptr()) }, v.len() as isize);
    assert!(audit::live(id));
    println!("DATA {id} {} {} {}", v.as_ptr().addr(), v.len(), v.capacity());
    println!("OBS [{:?},{:?}]", left, right);
    println!("WORDS {:?}", v);
    drop(cell);
    assert!(!audit::live(id));
    audit::report(id);
}
fn invoke(cached: &[u64], expected: &[u64]) {
    let ptr = cached.as_ptr();
    let len = cached.len();
    let proof = [4u8, 9, 7];
    let mut work = [0u64; 8];
    let public = [11, 12, 13, 14];
    let words = [
        proof.as_ptr().addr() as u64, proof.len() as u64,
        ptr.addr() as u64, len as u64, 11, 12, 13, 14,
        work.as_ptr().addr() as u64, work.len() as u64,
    ];
    let result = bridge514::dispatch(words, &proof, cached, public, &mut work, |ctx| {
        assert_eq!(ctx.program, ptr);
        assert_eq!(ctx.program_len, len);
        assert_eq!(ctx.public, public);
        // SAFETY: dispatch reborrows the two live input slices and the exclusive
        // work slice for this synchronous callback. Nothing escapes the call.
        unsafe {
            let input = std::slice::from_raw_parts(ctx.program, ctx.program_len);
            assert_eq!(input, expected);
            assert_eq!(std::slice::from_raw_parts(ctx.proof, ctx.proof_len), proof);
            let out = std::slice::from_raw_parts_mut(ctx.work, ctx.work_len);
            out[7] = input.len() as u64;
        }
        1
    });
    assert_eq!(result, Some(1));
    assert_eq!(work[7], len as u64);
    assert_eq!(cached, expected);
}
