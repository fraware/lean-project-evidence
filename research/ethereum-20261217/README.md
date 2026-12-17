# Lean Ethereum: research reset — 2026-12-17

## Disposition of October campaign

This branch descends from delivery/lean-ethereum-upstream-20261015 at 3ed32d92c5b0e35db5b11e645e663fbc19ee193a. All old handoff artifacts remain intact. Do not execute their publication scripts against closed or archived targets. Main is untouched.

- leanSpec #1203/#1204 remain open in an archived repository; the README directs new specification work to ethereum/EthLib. Retire the Python/SQLite delivery target, preserve the abstract monotonic reservation model and the historical four-file patch. No deployed-client refinement, rollback or multi-host guarantee.
- leanVM #533 and #610 closed unmerged on Nov 9; #595 closed unmerged Dec 16 (obsolete architecture); issue #494 closed completed Dec 16. The exact historical fold6/fold12 results are documented in handoff_leanvm_533/README.md. encode_spec remains admitted in that artifact; no upstream acceptance or binary correctness claimed.
- soundcalc #58 remains open; retain as a distinct quantitative security-accounting investigation. Do not conflate an elementary union bound with recursive knowledge soundness.
- LPE #51 is a draft do-not-merge experiment; close with its head e7352a00ba40ede3a8d91381b5ef4588ae967291 retained. No branch deletion, history rewrite, upstream post or main merge authorized by this record.

Historical evidence:
- Fold proof: https://github.com/fraware/lean-project-evidence/actions/runs/38479742934
- Exact patch reconstruction: https://github.com/fraware/lean-project-evidence/actions/runs/38480309105
- Signing tests: https://github.com/fraware/lean-project-evidence/actions/runs/38319468627
- Signing conformance: https://github.com/fraware/lean-project-evidence/actions/runs/38449298042
- Delivery gate: https://github.com/fraware/lean-project-evidence/actions/runs/38804313594

## New candidate: raw bytecode admission correspondence

Pinned source: leanEthereum/leanVM@1dc254984ed1ec6e8256bced8fe210871df777e2 (2026-12-17), Lean v4.36.0.
The arithmetization module explicitly excludes a raw-bytecode-to-Program loading theorem. It already proves canonical entry decoding (decode_eq_some_iff, decode_eq_none_iff). The Rust admission predicate is called by Bytecode::new, before IV hashing or block preparation. The Lean CLI separately decodes and checks re-encoding. We will reuse existing results, not duplicate them.

Pinned source files and blob IDs:
| Path | Blob |
|---|---|
| crates/verifier/src/bytecode.rs | 84a278e9df32406edc245c03f501deac7130851b |
| crates/verifier/src/layout.rs | f0d0618ae4ed034f66bb175d4184b73cc758d59b |
| formal/Spec/LeanIsa.lean | d275eded3c7658ea4dd18d67a144401a87493b0b |
| formal/Spec/Field.lean | read at pinned commit; blob not recorded here |
| formal/Proofs/lean_vm/LeanVM/Arithmetization/Bytecode.lean | 42ccf5d06b241d63d9dd12117e7d55b68aff3181 |
| formal/Proofs/lean_vm/LeanVM/Cli/Common.lean | f3c97ad5c067d24779568a2c417d852320117b6c |

Target mathematical statement, not a checked theorem:

For a finite sequence w of u64 lanes, under a representable 64-bit Rust slice length, let A(w) be the semantics of is_valid_encoding_of_a_leanisa_program on that slice; let L(w) be its pointwise K.ofLane conversion. Then A(w) iff there exists p : LeanIsaProgram such that bytecodeWords p = L(w). Scope is admission, not execution, hash security or polynomial evaluation. Distinguish the pure guard from Bytecode::new resource/allocation behavior. No claim of a vulnerability.

Proof decomposition:
1. Flag-word image: show the Rust bit test iff some valid KeccakFlags has that lane. Handle arbitrary high bits, not just 13-bit input. Reuse keccakFlags?_eq_some_iff and the exact bit encoding; prove the population count condition for the selected write modes.
2. Canonical row: prepend three zero words to the thirteen-coordinate decoder. Use decode_eq_some_iff and the six opcode cases to connect the spare slots and flags to the row guard. Offsets and SET limbs are unrestricted K words.
3. Shape: with n = length / 16, show the Rust checks equivalent to length = 16 * 2^k, k <= 30, on the intended 64-bit host. Include zero length, partial slots, and the upper bound. Do not allocate a huge slice to test symbolic lengths.
4. Stack: use the index bijection (slot, pc) -> slot*n + pc, and construct the typed instruction function from row decodes, then prove bytecodeWords equality in both directions.
5. Native link: extract/verify Rust guard semantics or explicitly name its transcription as a trusted premise. A kernel proof of the transcription alone is not a Rust implementation proof. Separately test native code and Lean decoder with shared pinned fixtures.

Existing native and Lean tests cover some flag combinations, canonical entries and mutations. Search did not reveal a full raw correspondence theorem, but is not exhaustive and owner confirmation is pending.

## Executed diagnostic

Run `node research/ethereum-20261217/bytecode-correspondence.mjs` (BigInt, no dependencies). The diagnostic uses independent executable transcriptions: the Rust row guard and construction of the image of typed Lean instruction encodings. It does not import, compile, or execute either upstream language.

Observed results in the tool's JavaScript runtime:
- 33 legal flag words; 8192 low-bit flags, 1683 high-bit perturbations.
- 24395 row comparisons; 2764 acceptances, zero disagreements.
- 4196 arithmetic shape comparisons (no huge allocation).
- 1026 program comparisons (six initial valid programs, single-word mutations, malformed lengths).
- Five planted guard mutations detected: ignored prefix, DEREF (1,1), ignored high flag bit, ignored KECCAK spare, dropped SET limb.
The program-level check shares the stack indexing expression across models; it is not independent validation of transposition. High-bit perturbations and random rows are bounded tests, not exhaustive u64 enumeration. No proof, upstream CI, performance, or review claims.

## Next acceptance gates
- Verify target ownership and absence of an overlapping patch with maintainers.
- Build the minimal upstream module at the exact pin with Lean v4.36.0; record actual source, dependency and toolchain identities, then check the new lemmas with axiom audit and no sorryAx. Full gate per formal/AGENTS.md and CONTRIBUTING.md before upstream submission.
- Native Rust and Lean tests on same inputs, including flag, malformed row/length and stacked-layout mutations.
- Explicitly state source-to-semantics boundary. Upstream patch only after review of scope and independently reproduced build.
- In parallel, map current recursion obligations from formal/LIMITATIONS.md and existing ArkLib work; no second implementation project until first scope is validated.

## Blockers
Local execution environment lacks Lean/Lake and Cargo/rustc; direct GitHub git access fails DNS. GitHub API source retrieval works. Historical connected upstream posting failed HTTP 403; current upstream posting permission not tested. No actual current Lean/Rust build or maintainer response yet. The branch is a research workspace, not a claim of completed proof.
