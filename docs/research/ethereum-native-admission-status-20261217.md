# Native admission research evidence (2026-12-17)

> **Current execution ledger (19 December 2026):** [ethereum-native-admission-status-20261219.md](ethereum-native-admission-status-20261219.md). The historical gate statuses below describe their original recording times; consult the newer ledger for completed follow-up CI results and remaining proof obligations.

Scope: upstream leanEthereum/leanVM 1dc254984ed1ec6e8256bced8fe210871df777e2; Rust 1.100.1 (20ddd0171), Lean 4.36.0, Kraken 6930e39c710ac5e5307612e985f97520858023ab. No upstream submission or production deployment claim.

## Closed flag-level proof chain

The optimized certificate gate [50116331181](https://github.com/fraware/lean-project-evidence/actions/runs/50116331181), job 154526401371, at 61aefc3214d02993ab0d56d81f59524ccc086999, succeeded. All 16 optimized artifact research declarations, ok_popcnt and the extended exec_sound passed the standard three-axiom audit, including optimized_decoder_certificate. The actual standalone ELF checker passed 62 exact bytes, all 21 instructions, RX segment and relocation exclusion. Combined flag/raw-bytecode research count is 53 (36 baseline + six optimized machine declarations + ok_popcnt + ten optimized linkage/composition declarations). The previous baseline certificate uses unmodified Kraken; the optimized certificate uses the documented research-only semantic extension. Neither establishes whole-process or whole-verifier correctness.

## Original private Rust guard

[50119787146](https://github.com/fraware/lean-project-evidence/actions/runs/50119787146), at be08655ea24df37084c86d0a56ddaafd5f4c59bf, reproduced the exact private is_valid_encoding_of_a_leanisa_program function from two independent source worktrees per CPU. The original source blobs were checked and unchanged. Both functions are 143 bytes; each has one R_X86_64_PLT32 relocation at 0x67 to the original row closure. Hashes:

- x86-64: 21400ecde27a05d9c0ad151eec91b4ae51f05b81eae545cf53b45ce16406ca51.
- Haswell: ce19f248ba9762cfb66b081e221a0fdeb548397ea70b6154dd4fe2535e4d3bd9.

The baseline length predicate uses n XOR (n-1) > n-1 (unsigned); the Haswell predicate uses POPCNT and a 32-bit comparison to 1. Both use a low-nibble test and compare n to 0x40000001. These observations refer to the object disassembly, not a proved machine contract. The appended safe research wrapper calls the original unchanged predicate body under the actual Cargo release profile; 33,810 checks per profile, 8,845 accepted per profile, no disagreements with the independent oracle. Mixed-opcode programs up to 1,024 rows, lengths 0–1024 with zero words, every slot replaced by u64::MAX at each constructed power-of-two size, and truncated/extended valid inputs. 67,620 calls, repeated structured inputs across two profiles. [Evidence ZIP](https://github.com/fraware/lean-project-evidence/actions/runs/50119787146/artifacts/17146093642).

## Actual original object linkage

[50120800115](https://github.com/fraware/lean-project-evidence/actions/runs/50120800115), at a550d9095dea52813336d3d1a24b119fa36b9efe, succeeded on both profiles. The original private symbol is globalized in a research copy of the object (symbol binding only); a separate pinned Rust caller invokes it through an unsafe extern "Rust" declaration with a valid shared slice. This is a deliberately controlled research-only ABI experiment, not a supported public API. The verifier source remains unchanged. The linked function and directly identified internal callee sections retain their original bytes outside recorded relocation fields; the root call displacement is independently checked to target the exact row closure. The check does not prove all relocation values/targets or dynamic dispatch behavior. The caller uses the same pinned compiler and target, and no fabricated raw pointers.

| Section | baseline bytes | Haswell bytes |
|---|---:|---:|
| outer guard | 143 | 143 |
| row closure | 1040 | 951 |
| iterator helper | 115 | 115 |
| identified internal total | 1298 | 1209 |

Row closure hashes: baseline f9d4f7de1354adeab1a34d2150a99d1c712cfa6a16a5a2e68fc192aef1bafcf7, Haswell 3a364345fd108521ea97c5975f50d164b0887b98a9e018c4caba00abcd27b05c. Helper hash both profiles 6d04c07c1aedc872798ce6b0976954e590e52e3bc76176211d57476a497a7d67. The relocation inventory has 1, 10, 2 relocations for the three sections, respectively. It is not a complete transitive execution proof: the closure includes a read-only jump table, indirect dispatch and panic paths; those require explicit treatment. KECCAK flags are inlined in this closure, so the existing standalone flag certificates do not automatically apply to the inlined bytes. This is a crucial boundary distinction. The object test passes the same 33,810 cases per profile, another 67,620 calls, not independent samples. [Full graph, bytes, relocation inventory and logs](https://github.com/fraware/lean-project-evidence/actions/runs/50120800115/artifacts/17146169366). The [durable object-section manifest](ethereum-native-admission-artifacts-20261217.json) at 3ac775e24420599971c153479b7afca06a32d94c reconstructs all six exact object sections from the successful disassembly log with continuous offsets, correct byte lengths and relocation counts. The SHA-256 values are those reported by the original extraction script; no independent recomputation is asserted.

## Immediate BT/BTS decoder qualification

[50120328680](https://github.com/fraware/lean-project-evidence/actions/runs/50120328680), at 02e31db45467b933125f255381c7bb6d4dd1048a, succeeded (12 dependency build jobs). A minimal research patch to the upstream decoder's 0F BA group accepts the canonical 32/64-bit register forms for /4 and /5, rejects other group fields, memory and noncanonical REX.R/X forms, and reuses the already existing semantics. All 16,384 canonical encodings (2 widths × 16 registers × 2 groups × 256 immediates) and 17 rejection controls passed. Three declarations passed the three-axiom gate; the sweep is executable testing, not a universal proof of decode adequacy. First gate 50120047888 failed due to a reserved identifier in the test encoder, not a passed gate. The patch is a candidate for independent upstream review. No upstream writes. Count including these three declarations: 56.

## Formal arithmetic and memory refinement candidates

- research/ethereum-admission-20261217/ResearchAdmission.lean: shift-based word count, exact shape equivalence, maximum length/byte-size bounds, exact slot multiplication/addition, no-wrap byte addressing, abstract aligned read-only word-slice relation, slot read equality, sequential short-circuit scan theorem and wordAdmission_iff. The initial gate 50119529506 failed on explicit Fin access and an unavailable List.mapM lemma. Run 50120328641 failed on an incomplete relational replacement and list read proof. Revision 7e7aec2bce94543fec490af0e7daa0bc839c50b3 fixed the substantive obligations; run 50121113335 then failed only on a redundant rfl after a completed rewrite. All eight printed footprints had only allowed axioms, but the failed gate is excluded. Revision 78f86f4487668deae8d5c68475ccdbacd4210c5a removes that redundant tactic. [50121907336](https://github.com/fraware/lean-project-evidence/actions/runs/50121907336) is in progress at recording. The abstract read relation is not actual Kraken byte-memory semantics.
- research/ethereum-admission-shape-20261217/ResearchShape.lean: candidate universal mathematical proofs of the observed baseline XOR idiom and optimized POPCNT idiom, and their conjunction with the nibble/cap tests. [50121517709](https://github.com/fraware/lean-project-evidence/actions/runs/50121517709) at c512e2cc14e81f6cfc3ee2b62ddc486c69e925ea failed on proof conversion scope, dependent induction syntax and strict tactic diagnostics. Revised at c3ef7bfa09032e88e69edab70cf71ccc6042f303; [50122295735](https://github.com/fraware/lean-project-evidence/actions/runs/50122295735) in progress at recording. The POPCNT proof uses Lean's standard cpop; its bridge to Kraken's cpop_ and exact branch flags is separate.

No pending declaration is counted until its full gate passes. No claim of native admission equivalence yet.

## Next proof boundary

1. Close the mathematical word-slice and actual compiler idiom proofs, then bind them to exact machine blocks.
2. Prove byte-memory representation and closure environment: little-endian 64-bit loads, base alignment, representable Rust slice extent, nonwrap, stack layout/separation, and precise pointer provenance assumptions.
3. Prove the loop under a row-closure contract, with invariant: 0 ≤ pc ≤ n and every previous row accepted, and show early exit and normal termination.
4. Qualify trailing-zero count semantics and the concrete jump table, its data relocation and all six targets. The baseline object also emits F3 48 0F BC FF: on CPUs lacking BMI1 the encoding is interpreted as BSF, whose nonzero-input result agrees with TZCNT but flags differ. The preceding one-hot test and subsequent comparison need to establish nonzero input and flag irrelevance before treating this as portable. The actual Rust bool return boundary is AL, not an arbitrary claim about full RAX; the root successful path writes only AL. Prove individual row paths with exact slot arithmetic, panic unreachability and inline flag correspondence; prove iterator helper contract.
5. Compose at the actual linked guard with the formal program image. This requires explicit code/data placement and all callee hypotheses, not just empirical root linkage.
