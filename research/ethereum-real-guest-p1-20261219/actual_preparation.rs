//! Evidence-only example run in the pinned native VM crate.
//!
//! Reads bytecode exported by the unmodified aggregation crate, calls the
//! original Bytecode::new and native_vm::prepare, performs an IV cross-check
//! against the independent Rust verifier implementation, and constructs a
//! second, different, shape-admitted program as a negative control.
//!
//! The hosted leanvm_verify call below is NOT the pinned linked assembly.

use std::fs::{self, File};
use std::io::{BufReader, BufWriter, Read, Write};
use std::path::PathBuf;

fn load(path: &PathBuf) -> Result<Vec<u64>, Box<dyn std::error::Error>> {
    let mut input = Vec::new();
    BufReader::new(File::open(path)?).read_to_end(&mut input)?;
    if input.len() % 8 != 0 { return Err("raw program has non-word-aligned length".into()); }
    let raw = input.chunks_exact(8)
        .map(|w| u64::from_le_bytes(w.try_into().expect("8-byte word")))
        .collect();
    Ok(raw)
}

fn dump(path: PathBuf, words: &[u64]) -> std::io::Result<()> {
    let mut out = BufWriter::with_capacity(1 << 20, File::create(path)?);
    for w in words { out.write_all(&w.to_le_bytes())?; }
    out.flush()
}

fn prepared_for(raw: &[u64]) -> Result<Vec<u64>, Box<dyn std::error::Error>> {
    let verifier = verifier::Bytecode::new(raw)?;
    let prepared = native_vm::prepare(raw);
    assert!(prepared.len() >= 5);
    assert_eq!(prepared[4], raw.len() as u64);
    let digest = verifier.fiat_shamir_iv();
    for (i, chunk) in digest.chunks_exact(8).enumerate() {
        let expected = u64::from_le_bytes(chunk.try_into().expect("8-byte limb"));
        assert_eq!(prepared[i], expected, "native Keccak IV mismatch at limb {i}");
    }
    Ok(prepared)
}

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let dir = PathBuf::from(std::env::args_os().nth(1)
        .ok_or("usage: lpe_actual_preparation OUTPUT_DIRECTORY")?);
    fs::create_dir_all(&dir)?;
    let raw = load(&dir.join("actual-guest.raw.u64le"))?;
    assert!(!raw.is_empty() && raw.len().is_power_of_two());
    assert_eq!(raw.len() % 16, 0);
    let prepared = prepared_for(&raw)?;
    dump(dir.join("actual-guest.prepared.u64le"), &prepared)?;

    // Produce a same-length *shape-valid* second program. Preserve the opcode
    // and instruction-slot shape, changing only one XOR operand. This is a
    // deliberately altered program, NOT a compiled guest of the protocol.
    let mut altered = raw.clone();
    let n = raw.len() / 16;
    let pc = (0..n).find(|&pc| raw[3*n+pc] == 1)
        .ok_or("the aggregation guest has no XOR instruction to mutate")?;
    let operand = 4*n+pc;
    altered[operand] ^= 1;
    assert_ne!(altered[operand], raw[operand]);
    let other = prepared_for(&altered)?;
    assert_eq!(altered.len(), raw.len());
    assert_eq!(other[4], prepared[4], "same-length negative must preserve header length");
    assert_ne!(other, prepared, "different valid program admitted as same prepared words");
    assert_ne!(other[..4], prepared[..4], "alteration did not change Fiat-Shamir IV");
    dump(dir.join("altered-valid-shape.prepared.u64le"), &other)?;
    // Intentionally do not persist the full altered raw image: record the mutation
    // location and value so the independent checker reconstructs it from the original.
    fs::write(dir.join("mutation.txt"), format!(
        "pc={pc}\noperand_slot=4\nraw_word_index={operand}\noriginal={}\nmutated={}\n",
        raw[operand], altered[operand],
    ))?;

    // Live ten-word context for the original upstream *hosted* native_vm entry.
    // The pinned assembly and the actual bindings require a separate check.
    let mut work = vec![0_u64; native_vm::WORK_WORDS];
    let proof: &[u8] = &[];
    let mut context: [u64; 10] = [
        proof.as_ptr() as u64, proof.len() as u64,
        prepared.as_ptr() as u64, prepared.len() as u64,
        0, 0, 0, 0, work.as_mut_ptr() as u64, work.len() as u64,
    ];
    let view = unsafe {
        std::slice::from_raw_parts(context[2] as *const u64, context[3] as usize)
    };
    assert_eq!(view, prepared);
    assert_eq!(unsafe { native_vm::leanvm_verify(context.as_mut_ptr()) }, 0,
               "an empty proof cannot verify");
    println!("PASS REAL PREPARATION: raw={} words prepared={} words changed_pc={pc} empty-proof rejected",
             raw.len(), prepared.len());
    Ok(())
}
