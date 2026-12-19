# P4 — Bind the proved native verifier to the exact aggregation guest

**Status, 19 December 2026:** source-anchored Rust caller hardening, warning-free release review, kernel-checked memory bridge, and the final linked x86-64 ELF/machine-entry validation have passed. **No upstream PR or deployment was made.**

## The concrete gap and the change

At leanEthereum/leanVM PR #1094 head 398ed7f6921d3a17551df57e1c3ac2c22eee2903, AggregateProof::__verify_with supplies its canonical Program to the verification callback. On supported Linux architectures, the bindings callback previously discarded that Program parameter and called proved_vm::verify_execution with a separately cached prepared_guest(), itself prepared from aggregation::unified_guest().stacked_bytecode().

The two original paths both used the canonical guest. There is no demonstrated vulnerability. The source change makes their intended identity an executable fail-closed condition:

- The callback passes program.stacked_bytecode() to prepared_guest.
- The function checks std::ptr::eq(caller, aggregation::unified_guest().stacked_bytecode()) before returning any prepared buffer.
- A different allocation, including a byte-identical copy, receives None, and the verifier callback returns false.
- The existing OnceLock continues to initialize and return only the canonical prepared guest.
- All code stays gated to 64-bit little-endian Linux x86_64/AArch64. Other binding paths are unchanged.

The guard is constant-time in the size of the bytecode by source inspection; no wall-clock latency or performance claim is made.

## Source and reproducibility

Pinned upstream Rust source Git blob: 1d0946c4276be37c102eeffd86c9f6c518591252.

Reviewed patcher Git blob: d661a5821e7dc372012c49a93a8661d2908e93ee, at research/ethereum-p4-bound-program-caller-20261219/patch_caller.py.

The patcher refuses unexpected upstream source hashes and modifies only bindings/rust/src/aggregate.rs. To reproduce from an exact checkout:

    python3 research/ethereum-p4-bound-program-caller-20261219/patch_caller.py --upstream upstream
    git -C upstream diff --check
    git -C upstream diff -- bindings/rust/src/aggregate.rs

    cd upstream/bindings
    cargo +1.100.1 test --release --locked -p lean-pq --lib prepared_guest_binding_tests -- --nocapture --test-threads=1
    cargo +1.100.1 clippy --release --locked -p lean-pq --lib -- -D warnings
    cargo +1.100.1 build --release --locked -p lean-pq-native

The exact proof and CI specifications are in:
- research/ethereum-p4-bound-program-caller-20261219/CallerBinding.lean
- .github/workflows/ethereum-p4-bound-caller.yml
- .github/workflows/ethereum-p4-elf-probe.yml

## Independent validation ledger

| Evidence | Status | Reproducible reference |
|---|---|---|
| Source-pinned patch and two unit tests | Passed | [P4 initial Rust CI](https://github.com/fraware/lean-project-evidence/actions/runs/50525123798) |
| Removal of identity guard | Rejected by dedicated mutation test | Same run, [artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50525123798/artifacts/17324493768) |
| Concurrent reuse of canonical OnceLock, content-copy rejection, modified program rejection | 3/3 tests passed | [P4 release review](https://github.com/fraware/lean-project-evidence/actions/runs/50526033396) |
| rustfmt exact modified source; Clippy -D warnings | Passed | Same run, [review artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50526033396/artifacts/17324848243) |
| Lean same-address word-memory uniqueness, EntryPre identity bridge, admitted-length arithmetic | Three kernel-checked theorems; standard axioms only, no sorryAx | [P4 Lean job](https://github.com/fraware/lean-project-evidence/actions/runs/50525123798), [proof artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50525123798/artifacts/17324915679) |
| Final rebuilt linked-ELF matcher | Accepted by exact upstream proved checker; one-byte instruction mutation rejected | [Final native ELF CI](https://github.com/fraware/lean-project-evidence/actions/runs/50526292365) |
| Real positive aggregation after patch | Accepted; complete 8,171,680-byte program at machine entry equals independently pinned canonical preparation, tested ABI preserved | Same run, [GDB evidence](https://github.com/fraware/lean-project-evidence/actions/runs/50526292365/artifacts/17324757802) |
| AArch64 | Cross-compilation and Clippy with warnings denied passed; 3/3 identity tests passed in QEMU AArch64. No AArch64 full aggregate/ELF/GDB proof claimed | [CI 50526714595](https://github.com/fraware/lean-project-evidence/actions/runs/50526714595), [artifact 17324564239](https://github.com/fraware/lean-project-evidence/actions/runs/50526714595/artifacts/17324564239) |

Final x86-64 linked ELF SHA-256: ec1441105ee06500752f763d88ffdcf642df3d6a1421f76fd43ce76fe00be2d5.

Actual native program SHA-256: d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203.

Machine checker comes from upstream pinned Lean CI run 50411596561 (artifact 17278303461), artifact ZIP SHA-256 9bc767c05ac4621ffd6ed415f31cc01aa5562132afc980338b4415cc4d19a49e.

## Precise formal contract and limitations

The P4 theorem same_range_same_words is general over Mem 64 and any word lists: two same-length lists read through wordView from one address in one memory state coincide. The theorem entry_program_is_canonical combines upstream NativeVm.Entry.EntryPre with an **explicit canonical memory-content and length witness** to obtain the exact program-identity premise used in P2. admitted_length_arithmetic_safe proves relevant lengths fit 64-bit arithmetic under an explicitly assumed maximum program size.

The canonical memory-content premise, the actual Rust std::ptr::eq and OnceLock implementation semantics, source-to-assembly compiler correctness, and full physical-to-Kraken memory refinement are **not** Lean-proved by P4. The P3 independent sparse-decoder and Keccak audit establish concrete executable agreement for the actual guest, not universal Rust-to-Lean preparation refinement.

The upstream x86-64 verifier theorem is itself conditional on full EntryPre, stack, GOT/rodata placement, ABI and host hypotheses. Passing the linked-ELF structural checker is powerful evidence of exact code bytes, not a proof of an arbitrary OS execution. Neither a proof of post-quantum aggregate-security soundness nor a deployed release is claimed.

## Next substantive proof target

Prove original Rust native_vm::prepare universally refines Lean NativeVm.Model.prepare under the admitted bytecode bounds, covering BTreeMap grouping, stable ties in sort_by_key, chunk boundaries, packed positions, Keccak and integer safety. Build a verified mapping from Rust-owned Vec/OnceLock memory into NativeVm.Entry.EntryPre, then formally specialize the upstream machine theorem to the actual compiled caller. Extend the approach to other critical callers and independent replay.

Because PR #1094 is currently unmerged, upstream integration should target its exact head or a subsequent verified rebased version. The minimal patch here is independently reproducible and ready for maintainer review. No upstream change was made.
