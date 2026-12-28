//! Strict-provenance checks at the typed bridge of the upstream prepared vector.
mod bridge514;

#[cfg(miri)]
fn controls(data: &mut Vec<u64>) {
    match std::env::args().nth(1).as_deref() {
        Some("foreign") => {
            let other = data.clone();
            let bad = other.as_ptr().with_addr(data.as_ptr().addr());
            assert_eq!(bad.addr(), data.as_ptr().addr());
            // Intentional Miri-only control. Equal addresses, wrong allocation.
            unsafe { std::hint::black_box(bad.read()); }
            panic!("foreign pointer survived");
        }
        Some("spare") => {
            let spare = &mut data.spare_capacity_mut()[0];
            *spare = std::mem::MaybeUninit::uninit();
            // Intentional Miri-only control inside capacity, outside initialized length.
            unsafe { std::hint::black_box(spare.as_ptr().read()); }
            panic!("uninitialized read survived");
        }
        _ => {}
    }
}

fn main() {
    let guest = [9,0,3,9,2,7,5,4,8,6,1,11,10,12,13,9,9,9,u64::MAX];
    let mut data = native_vm::prepare(&guest);
    assert_eq!((data.len(),data.capacity()),(49,64));
    #[cfg(miri)]
    controls(&mut data);
    // Keep an explicit uninitialized tail. The positive path never reads it.
    data.spare_capacity_mut().fill(std::mem::MaybeUninit::uninit());
    let proof = [4u8,9,7];
    let mut work = [0u64;8];
    let mut words = [proof.as_ptr().addr() as u64,3,data.as_ptr().addr() as u64,
                     data.len() as u64,1,2,3,4,work.as_ptr().addr() as u64,8];
    let public = [1,2,3,4];
    let result = bridge514::dispatch(words,&proof,&data,public,&mut work,|ctx| {
        let start = ctx.program;
        for (i,&word) in data.iter().enumerate() {
            let addr = (words[2] as usize).checked_add(8*i).unwrap();
            let ptr = start.with_addr(addr);
            // SAFETY: the live shared slice covers exactly the enumerated initialized
            // u64s. with_addr retains its provenance. The address never wraps.
            unsafe {
                assert_eq!(ptr.offset_from(start),i as isize);
                assert_eq!(ptr.read(),word);
            }
        }
        ctx.program_len as u64
    });
    assert_eq!(result,Some(49));
    words[3] = data.capacity() as u64;
    assert_eq!(bridge514::dispatch(words,&proof,&data,public,&mut work,
        |_| panic!("capacity accepted")),None);
    println!("PASS 533 checked 49 initialized words, rejected spare capacity");
}
