//! Independent, targeted differential tests for the original private DEREF guard.
//! The caller uses the same pinned rustc/target and a research-only private
//! Rust-ABI declaration; the verifier source and original object stay unchanged.

use std::hint::black_box;

use verifier::research_raw_admission;

const MODE_WORDS: [u64; 7] = [0, 1, 2, 3, 255, 1u64 << 63, u64::MAX];

fn accepted_mode(fpc: u64, ffp: u64) -> bool {
    (fpc == 0 && (ffp == 0 || ffp == 1)) || (fpc == 1 && ffp == 0)
}

/// All other rows are well-formed XOR instructions with zero operands.
/// A selected row is switched to DEREF with specified mode flags.
fn prepared_program(n: usize, pc: usize, fpc: u64, ffp: u64) -> Vec<u64> {
    let mut words = vec![0u64; 16 * n];
    for other_pc in 0..n {
        words[3 * n + other_pc] = 1; // OP_XOR
    }
    words[3 * n + pc] = 8; // OP_DEREF
    words[7 * n + pc] = fpc;
    words[8 * n + pc] = ffp;
    words
}

fn check(words: &[u64], expected: bool, n: usize, pc: usize, flags: (u64, u64)) {
    let result = research_raw_admission(black_box(words));
    assert_eq!(
        result, expected,
        "DEREF mismatch: n={n}, pc={pc}, f_pc={:#018x}, f_fp={:#018x}",
        flags.0, flags.1
    );
}

fn main() {
    let mut calls = 0usize;
    let mut accepted = 0usize;
    for log_n in 0..=8 {
        let n = 1usize << log_n;
        for pc in 0..n {
            for fpc in MODE_WORDS {
                for ffp in MODE_WORDS {
                    let words = prepared_program(n, pc, fpc, ffp);
                    let expected = accepted_mode(fpc, ffp);
                    check(&words, expected, n, pc, (fpc, ffp));
                    calls += 1;
                    accepted += usize::from(expected);
                }
            }

            // Every trailing slot is independently exercised under each
            // allowed mode. A single nonzero spare must reject the program.
            for (fpc, ffp) in [(0, 0), (0, 1), (1, 0)] {
                for slot in 9..16 {
                    let mut words = prepared_program(n, pc, fpc, ffp);
                    words[slot * n + pc] = 1u64 << ((pc + slot) % 64);
                    check(&words, false, n, pc, (fpc, ffp));
                    calls += 1;
                }
            }
        }
    }
    assert_eq!(calls, 35_770);
    assert_eq!(accepted, 1_533);
    println!("PASS: DEREF targeted 35770 calls, 1533 accepted");
}
