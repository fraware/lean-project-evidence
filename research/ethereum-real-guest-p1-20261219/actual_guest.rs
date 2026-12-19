//! Evidence-only example run in the pinned upstream aggregation crate.
//!
//! Exports the actual OnceLock guest's stacked bytecode, checks that the
//! AggregateProof callback receives the *same* Program object, and records
//! the verifier's own Fiat-Shamir IV. No proof is accepted or forged.
//!
//! CI copies this file to crates/aggregation/examples/ and leaves upstream
//! source unmodified after the run.

use aggregation::{unified_guest, AggregateClaims, AggregateProof, PROTOCOL_VERSION};
use std::fs::{self, File};
use std::io::{BufWriter, Write};
use std::path::PathBuf;

fn main() -> Result<(), Box<dyn std::error::Error>> {
    let output: PathBuf = std::env::args_os()
        .nth(1).ok_or("usage: lpe_actual_guest OUTPUT_DIRECTORY")?.into();
    fs::create_dir_all(&output)?;

    let guest = unified_guest();
    assert!(std::ptr::eq(guest, unified_guest()), "canonical OnceLock identity changed");
    let raw = guest.stacked_bytecode();
    assert!(!raw.is_empty() && raw.len().is_power_of_two());
    assert_eq!(raw.len(), guest.prog.len() * 16);
    let digest = guest.bytecode().fiat_shamir_iv();

    // Exercise the real aggregate proof's callback, using deliberately invalid
    // proof material. Returning false forces rejection before deferred checks.
    let vars = raw.len().trailing_zeros() as usize;
    let fake_wire = vec![0_u8; (vars + 1) * 24];
    let candidate = AggregateProof::from_bytes(&fake_wire)
        .expect("exact deferred claim prefix must be syntactically parseable");
    let mut invocations = 0_usize;
    let rejected = candidate.__verify_with(&AggregateClaims::default(), |program, public, bytes| {
        invocations += 1;
        assert!(std::ptr::eq(program, guest), "execution callback guest is not canonical");
        assert_eq!(program.stacked_bytecode().as_ptr(), raw.as_ptr());
        assert_eq!(program.stacked_bytecode().len(), raw.len());
        assert_eq!(program.bytecode().fiat_shamir_iv(), digest);
        assert_eq!(public.len(), 32);
        assert!(bytes.is_empty(), "the deliberately empty execution proof changed");
        false
    });
    assert!(!rejected && invocations == 1, "negative callback path was not exercised exactly once");

    let mut file = BufWriter::with_capacity(1 << 20, File::create(output.join("actual-guest.raw.u64le"))?);
    for word in raw {
        file.write_all(&word.to_le_bytes())?;
    }
    file.flush()?;

    let iv = digest.iter().map(|byte| format!("{byte:02x}")).collect::<String>();
    let metadata = format!(
        "protocol_version={PROTOCOL_VERSION}\ninstructions={}\nraw_words={}\nbytecode_variables={vars}\nverifier_iv={iv}\ncallback_count={invocations}\ncallback_rejected={}\n",
        guest.prog.len(), raw.len(), !rejected,
    );
    fs::write(output.join("actual-guest.txt"), metadata)?;
    println!("PASS REAL GUEST: instructions={} raw_words={} IV={iv} callback identity and reject checked",
             guest.prog.len(), raw.len());
    Ok(())
}
