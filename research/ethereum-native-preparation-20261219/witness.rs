//! Independent fixture producer calling upstream's unmodified native_vm::prepare.
//! Copy this example into the pinned upstream vm/examples/ directory in CI.
//! Its output is evidence about the linked Rust harness, not a proof of machine execution.

use std::fs;
use std::io;
use std::path::Path;

fn fixture_words(n: usize, variant: char) -> Vec<u64> {
    assert!(n.is_power_of_two());
    assert!(variant == 'A' || variant == 'B');
    let mut raw = vec![0_u64; 16 * n];
    for pc in 0..n {
        raw[3 * n + pc] = 1; // XOR opcode 2^0
        raw[4 * n + pc] = (pc + 1) as u64;
        raw[5 * n + pc] = (3 * pc + 7) as u64;
        raw[6 * n + pc] = (5 * pc + 13) as u64;
    }
    if variant == 'B' {
        raw[4 * n] += 1;
    }
    raw
}

fn write_words(path: &Path, words: &[u64]) -> io::Result<()> {
    let mut bytes = Vec::with_capacity(words.len() * 8);
    for word in words {
        bytes.extend(word.to_le_bytes());
    }
    fs::write(path, bytes)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let directory = std::env::args().nth(1)
        .ok_or("usage: lpe_preparation_witness <output-directory>")?;
    let output = Path::new(&directory);
    fs::create_dir_all(output)?;
    for n in [1_usize, 2, 512, 1024] {
        for variant in ['A', 'B'] {
            let raw = fixture_words(n, variant);
            let admitted = verifier::Bytecode::new(&raw)
                .expect("the original upstream verifier must admit each fixture");
            let prepared = native_vm::prepare(&raw);
            assert!(prepared.len() >= 5);
            assert_eq!(prepared[4], raw.len() as u64);
            let iv = admitted.fiat_shamir_iv();
            let iv_words: Vec<u64> = iv.chunks_exact(8)
                .map(|w| u64::from_le_bytes(w.try_into().expect("eight bytes"))).collect();
            assert_eq!(&prepared[0..4], &iv_words);

            // Invoke original entry on invalid empty proof, with a live ten-word context.
            // This does not claim successful verification or discharge EntryPre in Lean.
            let proof: &[u8] = &[];
            let mut work = vec![0_u64; native_vm::WORK_WORDS];
            let mut ctx: [u64; 10] = [
                proof.as_ptr() as u64, proof.len() as u64,
                prepared.as_ptr() as u64, prepared.len() as u64,
                0, 0, 0, 0, work.as_mut_ptr() as u64, work.len() as u64,
            ];
            assert_eq!(ctx[3] as usize, prepared.len());
            assert_eq!(ctx[2] as *const u64, prepared.as_ptr());
            let observed = unsafe {
                std::slice::from_raw_parts(ctx[2] as *const u64, ctx[3] as usize)
            };
            assert_eq!(observed, prepared.as_slice());
            let verdict = unsafe { native_vm::leanvm_verify(ctx.as_mut_ptr()) };
            assert_eq!(verdict, 0, "an empty proof must not verify");

            let prefix = format!("{variant}-n{n}");
            write_words(&output.join(format!("{prefix}.raw.u64")), &raw)?;
            write_words(&output.join(format!("{prefix}.prep.u64")), &prepared)?;
            write_words(&output.join(format!("{prefix}.ctx.u64")), &ctx)?;
            println!("PASS: {prefix} admitted; {} raw words; {} prepared words; context entry checked", raw.len(), prepared.len());
        }
    }
    Ok(())
}
