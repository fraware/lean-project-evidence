// Test-only module appended to pinned crates/verifier/src/bytecode.rs in a disposable checkout.
// The production predicate is called directly; the oracle constructs canonical row encodings.
#[cfg(test)]
mod research_bytecode {
    use super::{Bytecode, is_valid_encoding_of_a_leanisa_program, keccak_flags_are_valid};
    use std::collections::BTreeSet;

    fn legal_flags() -> BTreeSet<u64> {
        let mut words = BTreeSet::new();
        // One write mode, three legal input choices, and odd output only for state.
        for mode in (3..13).map(|bit| 1u64 << bit) {
            for input in [0, 1, 4] {
                words.insert(mode | input);
                if mode == 8 {
                    words.insert(mode | input | 2);
                }
            }
        }
        words
    }

    fn canonical(row: &[u64; 16], flags: &BTreeSet<u64>) -> bool {
        let mut encoded = [0; 16];
        encoded[3] = row[3];
        let end = match row[3] {
            1 | 2 | 16 => 7,
            4 => 8,
            8 => {
                if !matches!((row[7], row[8]), (0, 0) | (1, 0) | (0, 1)) {
                    return false;
                }
                9
            }
            32 => {
                if !flags.contains(&row[14]) {
                    return false;
                }
                15
            }
            _ => return false,
        };
        encoded[4..end].copy_from_slice(&row[4..end]);
        encoded == *row
    }

    fn seeds(flags: &BTreeSet<u64>) -> Vec<[u64; 16]> {
        let mut rows = Vec::new();
        for (opcode, end) in [(1, 7), (2, 7), (4, 8), (16, 7)] {
            let mut row = [0; 16];
            row[3] = opcode;
            for (i, word) in row[4..end].iter_mut().enumerate() {
                *word = u64::MAX - i as u64;
            }
            rows.push(row);
        }
        for (pc, fp) in [(0, 0), (1, 0), (0, 1)] {
            let mut row = [0; 16];
            row[3..9].copy_from_slice(&[8, 5, 6, 7, pc, fp]);
            rows.push(row);
        }
        for &flag in flags {
            let mut row = [0; 16];
            row[3] = 32;
            for (i, word) in row[4..14].iter_mut().enumerate() {
                *word = (i + 1) as u64;
            }
            row[14] = flag;
            rows.push(row);
        }
        rows
    }

    fn stack(rows: &[[u64; 16]]) -> Vec<u64> {
        (0..16).flat_map(|slot| rows.iter().map(move |row| row[slot])).collect()
    }

    fn program_oracle(words: &[u64], flags: &BTreeSet<u64>) -> bool {
        let n = words.len() / 16;
        if !n.is_power_of_two() || n > (1usize << 30) || words.len() != 16 * n {
            return false;
        }
        let mut rows = vec![[0; 16]; n];
        for (slot, column) in words.chunks_exact(n).enumerate() {
            for (pc, &word) in column.iter().enumerate() {
                rows[pc][slot] = word;
            }
        }
        rows.iter().all(|row| canonical(row, flags))
    }

    #[test]
    fn actual_flag_predicate() {
        let legal = legal_flags();
        let actual: Vec<u64> = (0..8192).filter(|&w| keccak_flags_are_valid(w)).collect();
        assert_eq!(actual, legal.iter().copied().collect::<Vec<_>>());
        let mut high_rejected = 0;
        for &w in &legal {
            for bit in 13..64 {
                assert!(!keccak_flags_are_valid(w | (1u64 << bit)));
                high_rejected += 1;
            }
        }
        println!("RESEARCH_FLAGS={}", actual.iter().map(u64::to_string).collect::<Vec<_>>().join(","));
        println!("RESEARCH_HIGH_REJECTED={high_rejected}");
    }

    #[test]
    fn actual_row_and_program_admission() {
        let flags = legal_flags();
        let seeds = seeds(&flags);
        let mut row_checks = 0;
        for row in &seeds {
            assert!(is_valid_encoding_of_a_leanisa_program(row));
            assert!(canonical(row, &flags));
            row_checks += 1;
            for i in 0..16 {
                for value in [0, 1, 2, 3, 8192, u64::MAX] {
                    let mut candidate = *row;
                    candidate[i] = value;
                    assert_eq!(is_valid_encoding_of_a_leanisa_program(&candidate),
                        canonical(&candidate, &flags), "row {candidate:?}");
                    row_checks += 1;
                }
            }
        }
        for w in 0..8192 {
            let mut row = [0; 16];
            row[3] = 32;
            row[14] = w;
            assert_eq!(is_valid_encoding_of_a_leanisa_program(&row), canonical(&row, &flags));
            row_checks += 1;
        }
        let mut program_checks = 0;
        let check = |words: &[u64]| {
            let expected = program_oracle(words, &flags);
            assert_eq!(is_valid_encoding_of_a_leanisa_program(words), expected);
            assert_eq!(Bytecode::new(words).is_ok(), expected);
        };
        for n in [1, 2, 4, 8, 16, 32] {
            let rows: Vec<_> = (0..n).map(|i| seeds[(i * 7 + n) % seeds.len()]).collect();
            let words = stack(&rows);
            assert!(program_oracle(&words, &flags));
            check(&words);
            program_checks += 1;
            for i in 0..words.len() {
                let mut candidate = words.clone();
                candidate[i] = u64::MAX;
                check(&candidate);
                program_checks += 1;
            }
            check(&words[1..]);
            let mut extra = words.clone();
            extra.push(0);
            check(&extra);
            program_checks += 2;
        }
        check(&[]);
        program_checks += 1;
        println!("RESEARCH_ROW_CHECKS={row_checks}");
        println!("RESEARCH_PROGRAM_CHECKS={program_checks}");
    }
}
