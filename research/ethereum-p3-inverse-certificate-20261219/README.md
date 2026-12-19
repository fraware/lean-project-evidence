# P3 — independently justified native prepared-program identity

**Status, 19 December 2026:** Three separate executable checks of the actual aggregation guest pass. Five Lean preparation facts are kernel checked, with two rejected formal mutations. An independent axiom-free Lean witness establishes the accepting entry's numeric memory and ABI geometry. **Universal Rust-to-Lean preparation refinement remains open.**

## Immutable upstream and evidence

- Upstream source: [leanEthereum/leanVM at 398ed7f](https://github.com/leanEthereum/leanVM/tree/398ed7f6921d3a17551df57e1c3ac2c22eee2903), PR #1094 (open when checked).
- Native Rust source: formal/Bridge/rustc_vm/vm/src/program.rs, Git blob c4101770d0c1930c0c6951e3329aa26427d41157.
- Lean model: formal/Bridge/NativeVm/Model/Program/Prepare.lean, Git blob d0c4dd541d069ea916ed9abb3d6f6cb3260d9fd0.
- Real aggregation guest: **8,388,608** little-endian 64-bit words, SHA-256 11b60dc963d683ceeb15a1182d2088aa1f446f3f9cd4919f3583da8e4938e796.
- Actual prepared words: **1,021,460**, SHA-256 d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203.
- Fiat–Shamir IV: 80ac70ec3ba10d1e2d316ed259ab9ad4493fb94745826e9177b8c9764330f251.

## CI gates and independently archived evidence

| Gate | Exact result | Evidence |
|---|---|---|
| Full inverse of actual native preparation | All 1,024 sparse blocks reconstructed and independently re-encoded; 161,100 member entries and 2,419,497 nonzero raw positions | [run 50521086364](https://github.com/fraware/lean-project-evidence/actions/runs/50521086364) |
| Parser falsification | Six round-trip fixture sizes and **13** genuinely rejected malformed or substituted representations | Same run |
| Independent domain-separated Keccak-256 | C11 implementation passes empty/abc known-answer tests and reproduces the full actual guest's IV | Same run, [artifact 17322219315](https://github.com/fraware/lean-project-evidence/actions/runs/50521086364/artifacts/17322219315) |
| Lean preparation model | Five kernel-checked declarations; standard axioms only, no sorryAx; two proof mutations rejected | Same run, [artifact 17322689317](https://github.com/fraware/lean-project-evidence/actions/runs/50521086364/artifacts/17322689317) |
| Actual accepting entry geometry | Numeric CountsOk, AreasOk, Fits, Disj, Apart, positive proof length, stack geometry; **zero axioms**, overlap mutation rejected | [run 50520834326](https://github.com/fraware/lean-project-evidence/actions/runs/50520834326), [artifact 17323310337](https://github.com/fraware/lean-project-evidence/actions/runs/50520834326/artifacts/17323310337) |

Earlier failed elaboration attempts are retained in CI and excluded from formal proof claims.

## Reproduction

The test inputs are archived under artifact lean-ethereum-actual-guest-p1 in [run 50495168217](https://github.com/fraware/lean-project-evidence/actions/runs/50495168217). Extract them into fixtures/ at the research repository root. This is the only required large input artifact; the original compiled project produces it independently of this P3 checker.

Structural and adversarial audit:

    PYTHONPATH=research/ethereum-p3-inverse-certificate-20261219 \
      python3 research/ethereum-p3-inverse-certificate-20261219/test_canonical_inverse.py

    python3 research/ethereum-p3-inverse-certificate-20261219/canonical_inverse.py \
      --raw fixtures/actual-guest.raw.u64le \
      --prepared fixtures/actual-guest.prepared.u64le \
      --metadata fixtures/actual-guest.txt \
      --report p3-canonical-inverse.json

Independent cryptographic oracle:

    cc -std=c11 -O2 -Wall -Wextra -Werror -pedantic \
      research/ethereum-p3-inverse-certificate-20261219/keccak_guest.c \
      -o /tmp/keccak_guest

    /tmp/keccak_guest --selftest
    /tmp/keccak_guest fixtures/actual-guest.raw.u64le

To kernel-check the new statements, use pinned upstream formal/Proofs/lean_vm_asm and Lean 4.36.0, copy PreparationFacts.lean to that workspace, and run:

    lake build +Bridge.NativeVm.Model.Program.Prepare
    lake env lean -DautoImplicit=false -DwarningAsError=true PreparationFacts.lean

The CI workflows pin the original model and toolchain, enforce a strict axiom allowlist, and compile intentionally broken proof variants to establish rejection.

## Exact proven and unproven boundaries

The Lean theorem P3Preparation.pack_positions_matches_rust_fold proves parity of the *manually transcribed* Rust reversed left fold and Lean's right fold for every input list under UInt64 semantics; it does not certify the Rust compiler or memory allocator. P3Preparation.prepared_parts_sound proves that independently established exact IV, canonical-body and actual-buffer facts suffice for P2's caller identity equality. These are certificate **premises**, not results proven for the full program by Lean.

The Python inverse and C Keccak checks give independently reproducible, source-pinned **executable** evidence that the actual prepared buffer is canonical and corresponds to the intended program. The original bindings' GDB snapshot and structural ELF checker from P1 establish a separate, single-invocation association with machine entry. The x86 verifier theorem's full EntryPre memory-content, stack-mapping, GOT/rodata and machine-image assumptions still require explicit proof at that boundary. The P3 positive-entry theorem settles numerical obligations only.

**Still open for the North Star:** general Rust prepare/Keccak/BTreeMap/stable-sort refinement, safe allocation and overflow preconditions, actual OnceLock and caller state transitions, a full Kraken memory witness for the concrete ELF invocation, and the original x86 admission code's machine-semantics proof.

No upstream modification, reviewed PR, production deployment or end-to-end cryptographic-security claim is made.
