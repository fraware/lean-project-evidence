//! Differential checks of the original compiled row-closure's inlined KECCAK
//! predicate. No call to the upstream public keccak flag helper is made in
//! the oracle. The private Rust-ABI binding is installed by pinned CI.

use std::hint::black_box;

use verifier::research_raw_admission;

fn expected_flag(word: u64) -> bool {
    let bit = |shift: u32| ((word >> shift) & 1) != 0;
    let mode_count = (word >> 5).count_ones() + u32::from(bit(3)) + u32::from(bit(4));
    word >> 13 == 0
        && mode_count == 1
        && !(bit(1) && !bit(3))
        && !(bit(2) && bit(0))
}

fn program(n: usize, pc: usize, flag: u64, final_slot: u64) -> Vec<u64> {
    let mut words = vec![0u64; 16 * n];
    for other_pc in 0..n {
        words[3*n + other_pc] = 1; // Canonical XOR
    }
    words[3*n + pc] = 32; // Canonical KECCAK
    words[14*n + pc] = flag;
    words[15*n + pc] = final_slot;
    words
}

fn check(n: usize, pc: usize, flag: u64, final_slot: u64) -> bool {
    let words = program(n, pc, flag, final_slot);
    let expected = expected_flag(flag) && final_slot == 0;
    let actual = research_raw_admission(black_box(&words));
    assert_eq!(
        actual, expected,
        "KECCAK mismatch n={n} pc={pc} flag={flag:#018x} slot15={final_slot:#018x}"
    );
    expected
}

fn main() {
    let mut calls = 0usize;
    let mut accepted = 0usize;
    let mut low_accepted = Vec::new();

    for flag in 0u64..8192 {
        if expected_flag(flag) {
            low_accepted.push(flag);
        }
        for n in [1, 2, 4] {
            let pc = n - 1; // exercise different column-major row addresses
            accepted += usize::from(check(n, pc, flag, 0));
            calls += 1;
        }
    }
    assert_eq!(low_accepted.len(), 33);

    for &flag in &low_accepted {
        for high_bit in 13..64 {
            let corrupted = flag | (1u64 << high_bit);
            assert!(!check(1, 0, corrupted, 0));
            calls += 1;
        }
        for n in [1, 2, 4] {
            assert!(!check(n, n - 1, flag, u64::MAX));
            calls += 1;
        }
    }

    // Independently seeded xorshift64* stream: high-bit rejection is tested
    // alongside the complete full-domain flag oracle above.
    let mut seed = 0x9e37_79b9_7f4a_7c15u64;
    for _ in 0..10_000 {
        seed ^= seed << 13;
        seed ^= seed >> 7;
        seed ^= seed << 17;
        accepted += usize::from(check(1, 0, seed, 0));
        calls += 1;
    }

    assert_eq!(calls, 36_358);
    assert_eq!(accepted, 99);
    println!("PASS: KECCAK targeted 36358 calls, 99 accepted");
}
