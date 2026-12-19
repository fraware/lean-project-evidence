#!/usr/bin/env python3
"""Apply a minimal fail-closed caller/guest identity patch to pinned upstream.

No upstream repository is written by this tool. CI checks out the precise
upstream PR head, checks its Git blob SHA, and applies this patch only to
the temporary checkout.

Security contract:
  - The execution callback's *actual supplied* bytecode must be the same
    slice object as aggregation::unified_guest().stacked_bytecode().
  - The OnceLock prepares only that singleton's bytes.
  - A content-identical copy in a different allocation is rejected too,
    deliberately: this is an identity contract, not a byte-equality test.
  - Invalid caller identity returns false before machine verification.

The Rust standard library's slice pointer equality, OnceLock publication and
borrow/lifetime safety are Rust-language / compiler assumptions, not Lean
proved by this patch.
"""

from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys

PINNED_GIT_BLOB = "1d0946c4276be37c102eeffd86c9f6c518591252"
RELATIVE = Path("bindings/rust/src/aggregate.rs")

OLD_PREPARER = '''/// The aggregation guest's program, prepared once for the proved verifier (`proved_vm::prepare`).
fn prepared_guest() -> &'static proved_vm::Prepared {
    static PREPARED: OnceLock<proved_vm::Prepared> = OnceLock::new();
    PREPARED.get_or_init(|| proved_vm::prepare(aggregation::unified_guest().stacked_bytecode()))
}
'''
NEW_PREPARER = '''/// Whether two bytecode slices name the same allocation and range.
///
/// This is a storage-identity check, not a value or digest comparison. The
/// verifier callback must use the exact canonical guest held by `unified_guest`.
#[cfg(all(
    target_os = "linux",
    target_pointer_width = "64",
    target_endian = "little",
    any(target_arch = "x86_64", target_arch = "aarch64")
))]
fn same_guest_storage(caller: &[u64], canonical: &[u64]) -> bool {
    std::ptr::eq(caller, canonical)
}

#[cfg(all(
    target_os = "linux",
    target_pointer_width = "64",
    target_endian = "little",
    any(target_arch = "x86_64", target_arch = "aarch64")
))]
/// The proved verifier's prepared guest, bound to the callback's actual program.
///
/// The `None` path prevents verification under a cached program different from
/// the caller-supplied guest. The once-initialized buffer always derives from
/// the canonical `unified_guest` object, and subsequent calls perform only
/// a constant-time allocation-identity check.
fn prepared_guest(caller: &[u64]) -> Option<&'static proved_vm::Prepared> {
    let canonical = aggregation::unified_guest().stacked_bytecode();
    if !same_guest_storage(caller, canonical) {
        return None;
    }
    static PREPARED: OnceLock<proved_vm::Prepared> = OnceLock::new();
    Some(PREPARED.get_or_init(|| proved_vm::prepare(canonical)))
}
'''
OLD_CALLBACK = '''            let accepted = proof.__verify_with(&claims, |_, public_input, bytes| {
                proved_vm::verify_execution(prepared_guest(), public_input, bytes)
            });'''
NEW_CALLBACK = '''            let accepted = proof.__verify_with(&claims, |program, public_input, bytes| {
                let Some(prepared) = prepared_guest(program.stacked_bytecode()) else {
                    return false;
                };
                proved_vm::verify_execution(prepared, public_input, bytes)
            });'''
NEW_TESTS = '''
#[cfg(all(
    test,
    target_os = "linux",
    target_pointer_width = "64",
    target_endian = "little",
    any(target_arch = "x86_64", target_arch = "aarch64")
))]
mod prepared_guest_binding_tests {
    use super::{prepared_guest, same_guest_storage};

    #[test]
    fn a_concurrent_calls_share_one_canonical_preparation() {
        let canonical = aggregation::unified_guest().stacked_bytecode();
        let pointers = std::thread::scope(|scope| {
            let workers: Vec<_> = (0..8)
                .map(|_| {
                    scope.spawn(|| {
                        prepared_guest(canonical)
                            .expect("canonical guest must prepare")
                            as *const proved_vm::Prepared as usize
                    })
                })
                .collect();
            workers
                .into_iter()
                .map(|worker| worker.join().expect("preparation worker must succeed"))
                .collect::<Vec<_>>()
        });
        assert_eq!(pointers.len(), 8);
        assert!(pointers.iter().all(|&ptr| ptr == pointers[0]));
    }

    #[test]
    fn rejects_different_storage_even_when_program_words_equal() {
        let canonical = [11_u64, 17, 0, 29];
        let exact = &canonical[..];
        let copy = canonical.to_vec();

        assert!(same_guest_storage(exact, exact));
        assert!(!same_guest_storage(exact, &copy));
        assert!(!same_guest_storage(exact, &exact[1..]));
    }

    #[test]
    fn binds_actual_guest_and_rejects_copy_and_modified_program() {
        let canonical = aggregation::unified_guest().stacked_bytecode();
        assert!(prepared_guest(canonical).is_some());

        let copy = canonical.to_vec();
        assert_eq!(copy, canonical);
        assert!(prepared_guest(&copy).is_none());

        let mut modified = copy;
        modified[0] ^= 1;
        assert!(prepared_guest(&modified).is_none());

        // Rechecking the original program also tests the initialized OnceLock path.
        assert!(prepared_guest(aggregation::unified_guest().stacked_bytecode()).is_some());
    }
}
'''


def verify_git_blob(path: Path) -> None:
    result = subprocess.run(
        ["git", "hash-object", "--", str(path)],
        capture_output=True, text=True, check=True,
    )
    found = result.stdout.strip()
    if found != PINNED_GIT_BLOB:
        raise ValueError(f"{path}: unexpected upstream blob {found}; expected {PINNED_GIT_BLOB}")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--upstream", type=Path, required=True)
    parser.add_argument("--skip-test-insertion", action="store_true")
    args = parser.parse_args()
    file = args.upstream / RELATIVE
    verify_git_blob(file)
    original = file.read_text(encoding="utf-8")
    for fragment, label in ((OLD_PREPARER, "prepared guest"),
                            (OLD_CALLBACK, "original callback")):
        if original.count(fragment) != 1:
            raise ValueError(f"source has {original.count(fragment)} occurrences of {label}; expected 1")

    patched = original.replace(OLD_PREPARER, NEW_PREPARER)
    patched = patched.replace(OLD_CALLBACK, NEW_CALLBACK)
    if not args.skip_test_insertion:
        patched += NEW_TESTS
    if patched == original:
        raise AssertionError("patch was accidentally a no-op")
    file.write_text(patched, encoding="utf-8")
    print("PATCHED:", RELATIVE, "from pinned blob", PINNED_GIT_BLOB)
    print("Enforced: callback program storage identity => canonical once-prepared guest")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"FAIL CLOSED: {error}", file=sys.stderr)
        raise SystemExit(1) from error
