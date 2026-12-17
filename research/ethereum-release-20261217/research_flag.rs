//! Research-only consumer of the unchanged verifier API, built by Cargo
//! with the upstream release profile. The exported symbols are diagnostic
//! call boundaries, not claims about the deployed verifier.
use std::hint::black_box;

#[unsafe(no_mangle)]
#[inline(never)]
pub extern "C" fn research_flag_cargo(word: u64) -> bool {
    verifier::keccak_flags_are_valid(word)
}

#[unsafe(no_mangle)]
#[inline(never)]
pub extern "C" fn research_admission_cargo(word: u64) -> bool {
    let mut row = [0u64; 16];
    row[3] = 1 << verifier::layout::OP_KECCAK;
    row[verifier::KECCAK_BYTECODE_FLAG_SLOT] = word;
    verifier::Bytecode::new(&row).is_ok()
}

fn expected(word: u64) -> bool {
    let mode_count = (word >> 5).count_ones() + ((word >> 3) & 1) as u32
        + ((word >> 4) & 1) as u32;
    word < 8192 && mode_count == 1 && (word & 2 == 0 || word & 8 != 0)
        && (word & 4 == 0 || word & 1 == 0)
}

fn main() {
    let valid: Vec<_> = (0..8192).filter(|&word| expected(word)).collect();
    assert_eq!(valid.len(), 33);
    let inputs = (0..8192).chain(valid.iter().flat_map(|&word| (13..64).map(move |bit| word | (1u64 << bit))));
    let mut count = 0;
    for word in inputs {
        let w = black_box(word);
        assert_eq!(research_flag_cargo(w), expected(word), "flag {word:#x}");
        assert_eq!(research_admission_cargo(w), expected(word), "admission {word:#x}");
        count += 1;
    }
    println!("PASS: release flag and Bytecode::new calls: {count} each");
}
