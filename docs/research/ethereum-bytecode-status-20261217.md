# Raw bytecode research gate — 2026-12-17

Source: leanEthereum/leanVM@1dc254984ed1ec6e8256bced8fe210871df777e2. Research workflow revision: e7356af1b2f52acc6e6ccea9f1ba51697fc17674.

[Workflow run 50062095961](https://github.com/fraware/lean-project-evidence/actions/runs/50062095961).

## Recorded native evidence

The [native-admission job](https://github.com/fraware/lean-project-evidence/actions/runs/50062095961/job/154335245379) completed successfully. Its downloaded job log confirms the two test functions passed (0 failed, 20 unrelated tests filtered out), rustc 1.100.1 (20ddd0171 2026-11-25), cargo 1.100.1 (3acc79c0c 2026-11-05), and the following exact output:

```
RESEARCH_FLAGS=8,9,10,11,12,14,16,17,20,32,33,36,64,65,68,128,129,132,256,257,260,512,513,516,1024,1025,1028,2048,2049,2052,4096,4097,4100
RESEARCH_HIGH_REJECTED=1683
RESEARCH_ROW_CHECKS=12072
RESEARCH_PROGRAM_CHECKS=1027
```

The upstream source blobs are checked before a test-only module is appended to the verifier bytecode source. The original production functions are executed. Program checks also call Bytecode::new. The Rust oracle constructs expected canonical row encodings, using an independently enumerated set of valid flag words. It is not a Lean specification interpreter. Native and Lean checks have distinct jobs and compare against a common expected flag image. The test corpus is finite; malformed lengths, selected word mutations, exhaustive low thirteen bits and high-bit perturbations are covered. Native flags are 8192 + 1683 cases, native rows and programs are separate counts, and some inputs overlap. Do not represent these as distinct exhaustive program inputs or a proof. No bug or security vulnerability was identified by these checks.

## Lean gate: successful, observed from final job log

The complete workflow finished successfully at 2026-12-17T13:21:04Z. The [Lean job](https://github.com/fraware/lean-project-evidence/actions/runs/50062095961/job/154335245948) built 4,272 jobs in the targeted upstream decoder dependency cone, using Lean 4.36.0 (611c117bfaf7b7ae1cfcf246ce6fba31e8f509e9). It independently produced exactly the same 33 flag words and rejected all 1,683 high-bit perturbations. All six named theorem declarations elaborated successfully with accepted axiom footprints: entryOfSlots_instructionSlots uses propext and Quot.sound; the remaining five use those two and Classical.choice. No sorryAx or other axiom appears. The source pin and exact source blob checks passed.

The six named candidate declarations in ResearchBytecode.lean extend the existing canonical entry decoder to sixteen slots, characterize rejection, construct a typed program from an already sized family of decodable rows, and establish a flag-word range bound and high-bit rejection in the model. The program lemma is one direction on a pre-sized row family: it is not raw-slice loading, a full inverse of stacking, or an arithmetic shape theorem. These declarations have elaborated against the actual upstream definitions. The workflow checks the exact named axiom footprints against {propext, Classical.choice, Quot.sound}; no other axiom is acceptable. The log checker requires exactly one footprint per target theorem and rejects missing or duplicate results.

## Next critical proof obligations

1. Preserve the observed successful gate at e7356af1b2f52acc6e6ccea9f1ba51697fc17674 and independently check any extension against that baseline. No upstream submission until the proposed scope is complete.
2. Prove the low-bit Rust-style predicate equivalent to the model's flag decoder for n < 8192, then combine with the high-bit argument over the full word domain. A bounded kernel decision proof is acceptable for the finite subproblem only if the kernel actually checks it and cost is measured.
3. Prove exact Rust-style row admission against the sixteen-slot decoder; use the existing opcode and DEREF decoding lemmas, and the flag characterization. Preserve all unrestricted field operands.
4. Prove the length check equivalent to 16 * 2^k, 0 <= k <= 30, on representable 64-bit slice lengths. Prove slot-major indexing, extraction and reconstruction in both directions. Reuse typed instruction family lemma.
5. Establish source-to-semantics binding or explicitly restrict the result to a named transcription. Native agreement on a corpus cannot discharge this link.
6. Re-run a clean pinned verification and check build cost and upstream contribution requirements. Maintainer coordination and scope acceptance are still open. A search for public PRs with bytecode correspondence keywords returned no exact overlapping PR; that search is not exhaustive.

No production upstream files, main branch, or historical delivery package were changed. The new research files and workflow reside exclusively on the research branch. The current workflow is a scoped research gate, not the complete leanVM formal or Rust test suite.

## Second gate and executable binding strategy

A new candidate revision a0c9c04722d4c4fd39e42140b7ea9c2efe1255ae extends the verified baseline with an arithmetic flag transcription, finite kernel decision subproblem split into 32 groups of 256, a full-word reduction using the checked range lemma, a DEREF pair characterization, opcode-specific and whole-row guard characterization, and numeric opcode constants. The gate is [run 50063334936](https://github.com/fraware/lean-project-evidence/actions/runs/50063334936). The original run failed in the DEREF spare-coordinate case: the conjunction hypothesis had been simplified without resolving the corresponding if-expression. The three dependent results were rejected (sorryAx in failed elaboration output). The repair at 63b4c76dea366a382d6900ab75bac768e339347c makes the conjunction explicit, with no change to statement or hypotheses. [Run 50065281063](https://github.com/fraware/lean-project-evidence/actions/runs/50065281063) succeeded; [Lean job 154346277471](https://github.com/fraware/lean-project-evidence/actions/runs/50065281063/job/154346277471) logs all twelve accepted axiom footprints and 4,272 build jobs. The full-domain flagModel_eq_decoder, derefGuard_eq_decoder, entryGuard_eq_decode, rowGuard_eq_decode, rowGuard_eq_true_iff and opcode_word_codes are now kernel-checked at that immutable revision. The first and last of the twelve use propext and Quot.sound; all other audited declarations use those plus Classical.choice. No sorryAx remains in that verified revision.

For the source-to-semantics boundary, prefer investigating the existing upstream proof infrastructure before importing a new formal framework:
- [formal/Bridge/rustc/build.sh](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Bridge/rustc/build.sh) builds and pins exact signature assembly artifacts; its script documents target restrictions, reproducible code-generation settings and the distinction between rustc assembly and object generation.
- [formal/Proofs/elf/README.md](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Proofs/elf/README.md) exposes the Kraken-based instruction semantics, sound symbolic block executor, and ELF layout linkage.
- [formal/Proofs/lean_sig_asm/TCB.md](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Proofs/lean_sig_asm/TCB.md) explicitly distinguishes proved, checked and trusted facts.

Proposed next experiment (unexecuted): export and compile the actual flag predicate in a source-pinned harness; inspect the emitted instruction sequence, particularly population count lowering and target feature requirements. If the supported Kraken instruction subset suffices, prove the exact artifact's return value against the checked flag model, with the appropriate ABI and machine-state preconditions. If it does not, evaluate source-level Rust extraction or a narrowly scoped bitvector semantic bridge. The proof of a separately compiled harness does not automatically cover inlined production code: linking/identity of the deployed artifact, compiler configuration, and machine semantics are explicit remaining obligations. No upstream change or architecture decision made on behalf of maintainers.

## Arbitrary raw bytecode — third gate

The extension at 1f82a7a693fac58d2c2653279fb8fa571e03f2a3 adds shapeModel_iff, stackRows_eq_ofFn, stackRows_length, stackRows_rawRows, rawRows_stackRows and rawProgramGuard_iff. The latter states that the arithmetic model of admission on any finite List K is equivalent to membership in the exact upstream bytecodeWords image of LeanIsaProgram. The source transcription uses mathematical division by 16, power-of-two and size checks, and slot-major indexing. The proof uses List.ofFn_mul and quotient/remainder identities; both reconstruction directions are included. The modeled guard is a Prop, not a proof of native termination, resource behavior, slice semantics or Rust-to-machine compilation.

[Run 50065791124](https://github.com/fraware/lean-project-evidence/actions/runs/50065791124) failed the Lean step on a remaining Fin-index definitional equality and strict linter/deprecation diagnostics. The repair at 879c0eb67191101b54aebffc23510b740e55fd24 closes the equality explicitly and removes unused/deprecated simp arguments. [Run 50066308210](https://github.com/fraware/lean-project-evidence/actions/runs/50066308210) has a successful native job; Lean job 154349836572 and the complete workflow succeeded (2026-12-17T13:43:11Z). The downloaded log shows 4,272 successful build jobs, exact agreement on all 33 flag words, 1,683 high-bit rejections and all eighteen named axiom checks accepted. The full rawProgramGuard_iff theorem depends only on propext, Classical.choice and Quot.sound. All eighteen declarations are verified at 879c0eb67191101b54aebffc23510b740e55fd24. The exact upstream program image theorem for the modeled guard is established; executable binding is not.

## Compiled artifact feasibility

The independent workflow ethereum-flag-artifact.yml compiles the original verifier crate from the pinned commit, under rustc 1.100.1, x86_64-unknown-linux-gnu, with x86-64 and haswell target CPUs. It is an experiment on a standalone object function, not the deployed Cargo/LTO binary. The first run 50066182806 failed after compilation before printing any artifact; there was insufficient tracing to identify the failing shell assertion. The second version enables link-dead-code to retain the standalone symbol, prints command traces and symbol counts, and tests exact extracted bytes and absence of relocations across two worktrees. [Run 50066409959](https://github.com/fraware/lean-project-evidence/actions/runs/50066409959) failed because the broad symbol filter selected both the function and a compiler-generated closure. Restricting the selector to the exact Rust v0 function-symbol form fixed the problem. [Run 50066731404](https://github.com/fraware/lean-project-evidence/actions/runs/50066731404), job 154351312914, at 673871d54a98121ba6acffcc6fb579f482efe3ad, succeeded.

| Target CPU | Section length | SHA-256 |
|---|---:|---|
| x86-64 | 147 bytes | 2410edac4137bd8a10cb8d46dbdf7b0e88df1ba642060db52f82f7a171ee9dde |
| haswell | 62 bytes | 39771baebe57a1eb9285a54794ac4f83a74857d6008f8724afdeb0fc88b08cf0 |

Both profiles reproduced exact function bytes and symbol identity in two independent source worktrees; the gate rejects section relocations. The compiler is rustc 1.100.1 (20ddd01716a87c0fcf06ae4752d85a4abc15bcdf), LLVM 23.1.5. The complete exact hex, disassembly, compiler options and provenance are persisted in [ethereum-flag-artifacts-20261217.json](ethereum-flag-artifacts-20261217.json). Both recorded SHA-256 digests and lengths were independently recomputed from the hex using Python hashlib. [CI artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50066731404/artifacts/17121484443) (retention 30 days). These are standalone function sections, not a linked deployment or proof of machine behavior.

The baseline compiler emits software population count (SWAR) and the Haswell compiler emits POPCNT. Both have a three-branch rejection tail and return the decision in AL. The baseline uses no observed POPCNT. Prefer that profile for an initial Kraken feasibility proof, subject to verifying all used instructions, flags, and return/ABI semantics; verify the exact machine bytes and their decoding rather than relying solely on disassembly. Haswell requires POPCNT semantics or a different verification route. No actual machine-code proof has been produced.

Inspection of Kraken at upstream's exact pin 6930e39c710ac5e5307612e985f97520858023ab found SETcc and CMOVcc semantics, but no POPCNT instruction in the inspected X64 Syntax, Semantics, OmniSemantics or parser syntax files. This is a feasibility constraint if the optimized artifact uses POPCNT; do not assume an instruction absent from those files is unsupported everywhere until the complete dependency path is checked. Baseline code generation may avoid POPCNT. A machine-level theorem must use a supported, validated instruction semantics or an explicit additional trusted/proved semantic component. No source-to-executable theorem has been established.
