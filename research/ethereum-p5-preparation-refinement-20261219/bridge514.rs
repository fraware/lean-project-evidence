//! Linux 64-bit verifier context. Numeric slots constrain the call.
//! The callback receives pointers derived exclusively from live slice borrows.
use core::marker::PhantomData;
use core::mem::{align_of, offset_of, size_of};

#[repr(C)]
pub(super) struct Context<'a> {
    pub(super) proof: *const u8,
    pub(super) proof_len: usize,
    pub(super) program: *const u64,
    pub(super) program_len: usize,
    pub(super) public: [u64; 4],
    pub(super) work: *mut u64,
    pub(super) work_len: usize,
    loans: PhantomData<(&'a [u8], &'a [u64], &'a mut [u64])>,
}

const _: () = {
    assert!(size_of::<Context<'static>>() == 80);
    assert!(align_of::<Context<'static>>() == 8);
    assert!(offset_of!(Context<'static>, proof) == 0);
    assert!(offset_of!(Context<'static>, proof_len) == 8);
    assert!(offset_of!(Context<'static>, program) == 16);
    assert!(offset_of!(Context<'static>, program_len) == 24);
    assert!(offset_of!(Context<'static>, public) == 32);
    assert!(offset_of!(Context<'static>, work) == 64);
    assert!(offset_of!(Context<'static>, work_len) == 72);
};

pub(super) fn dispatch(
    words: [u64; 10],
    proof: &[u8],
    program: &[u64],
    public: [u64; 4],
    work: &mut [u64],
    call: impl for<'a> FnOnce(&mut Context<'a>) -> u64,
) -> Option<u64> {
    let dst = work.as_mut_ptr();
    let expected = [
        proof.as_ptr().addr() as u64, proof.len() as u64,
        program.as_ptr().addr() as u64, program.len() as u64,
        public[0], public[1], public[2], public[3],
        dst.addr() as u64, work.len() as u64,
    ];
    if words != expected {
        return None;
    }
    let mut ctx = Context {
        proof: proof.as_ptr(), proof_len: proof.len(),
        program: program.as_ptr(), program_len: program.len(),
        public, work: dst, work_len: work.len(), loans: PhantomData,
    };
    Some(call(&mut ctx))
}
