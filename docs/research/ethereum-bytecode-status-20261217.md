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

A new candidate revision a0c9c04722d4c4fd39e42140b7ea9c2efe1255ae extends the verified baseline with an arithmetic flag transcription, finite kernel decision subproblem split into 32 groups of 256, a full-word reduction using the checked range lemma, a DEREF pair characterization, opcode-specific and whole-row guard characterization, and numeric opcode constants. The gate is [run 50063334936](https://github.com/fraware/lean-project-evidence/actions/runs/50063334936). At this observation its native job passed, Lean job was still in setup. No new proof claim until final logs and axiom checks are observed; the previous six-theorem result remains valid at its immutable revision.

For the source-to-semantics boundary, prefer investigating the existing upstream proof infrastructure before importing a new formal framework:
- [formal/Bridge/rustc/build.sh](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Bridge/rustc/build.sh) builds and pins exact signature assembly artifacts; its script documents target restrictions, reproducible code-generation settings and the distinction between rustc assembly and object generation.
- [formal/Proofs/elf/README.md](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Proofs/elf/README.md) exposes the Kraken-based instruction semantics, sound symbolic block executor, and ELF layout linkage.
- [formal/Proofs/lean_sig_asm/TCB.md](https://github.com/leanEthereum/leanVM/blob/1dc254984ed1ec6e8256bced8fe210871df777e2/formal/Proofs/lean_sig_asm/TCB.md) explicitly distinguishes proved, checked and trusted facts.

Proposed next experiment (unexecuted): export and compile the actual flag predicate in a source-pinned harness; inspect the emitted instruction sequence, particularly population count lowering and target feature requirements. If the supported Kraken instruction subset suffices, prove the exact artifact's return value against the checked flag model, with the appropriate ABI and machine-state preconditions. If it does not, evaluate source-level Rust extraction or a narrowly scoped bitvector semantic bridge. The proof of a separately compiled harness does not automatically cover inlined production code: linking/identity of the deployed artifact, compiler configuration, and machine semantics are explicit remaining obligations. No upstream change or architecture decision made on behalf of maintainers.
