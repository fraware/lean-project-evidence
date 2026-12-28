mod bridge514;
mod audit;
#[global_allocator]
static HEAP: audit::Audit<std::alloc::System> = audit::Audit(std::alloc::System);

fn ticket(v: &Vec<u64>) -> usize {
    let id = audit::lpe_generation_512(v.as_ptr().addr(), v.capacity() * 8);
    assert_ne!(id, 0);
    id
}

// Three real preparations, four concurrent typed calls, three deallocations.
use std::sync::Barrier;

fn inspect(data: &Vec<u64>, expected: &[u64], role: usize, fence: &Barrier) {
    let k = ticket(data);
    let p = data.as_ptr().addr();
    audit::event(k, p, 10 + role);
    fence.wait();
    invoke(data, expected);
    assert_eq!(ticket(data), k);
    audit::event(k, p, 20 + role);
}

fn main() {
    let guest = [9,0,3,9,2,7,5,4,8,6,1,11,10,12,13,9,9,9,u64::MAX];
    let a = native_vm::prepare(&guest);
    let b = native_vm::prepare(&guest);
    let ka = ticket(&a);
    let kb = ticket(&b);
    assert!(ka < kb);
    let expected = a.as_slice();
    let fence = Barrier::new(4);
    std::thread::scope(|scope| {
        for (role,data) in [&a,&b,&a,&b].into_iter().enumerate() {
            let sync = &fence;
            scope.spawn(move || inspect(data, expected, role, sync));
        }
    });
    drop(b);
    assert!(!audit::live(kb));
    let c = native_vm::prepare(&guest);
    let kc = ticket(&c);
    assert!(kb < kc);
    inspect(&c, &a, 4, &Barrier::new(1));
    drop(c);
    drop(a);
    assert!(!audit::live(ka) && !audit::live(kc));
    audit::report_ordered([ka,kb,kc]);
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
