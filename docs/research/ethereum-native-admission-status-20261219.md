# Lean Ethereum native admission: verified ledger (19 December 2026)

This ledger distinguishes **Lean-kernel-checked source/memory models**, **exact linked native artifact evidence**, **native differential testing**, and **outstanding machine equivalence**. It is not a security guarantee for a deployed verifier.

## Immutable inputs and branch

- Upstream source: [leanEthereum/leanVM @ 1dc254984ed1ec6e8256bced8fe210871df777e2](https://github.com/leanEthereum/leanVM/tree/1dc254984ed1ec6e8256bced8fe210871df777e2).
- Upstream guard source blob: `crates/verifier/src/bytecode.rs`, Git blob `84a278e9df32406edc245c03f501deac7130851b`.
- Research: `fraware/lean-project-evidence`, `research/ethereum-reset-20261217`; all new actions read-only relative to upstream.
- Native: rustc 1.100.1, x86_64-unknown-linux-gnu, `-C opt-level=3 -C codegen-units=1 -C panic=abort -C overflow-checks=no -C link-dead-code=yes`, CPU profiles `x86-64` and `haswell`. Independent linked-object probes are research-only and use an unsafe Rust ABI boundary for a private symbol; the source implementation is not modified.
- Formal: Lean 4.36.0, pinned upstream theorem definitions and dependencies; `-DautoImplicit=false -DwarningAsError=true`; fail-closed axiom allowlist `propext`, `Classical.choice`, `Quot.sound`.

## Green gates

| Evidence | Completed gate | Verified outcome |
|---|---|---|
| Program image and row decoder | [50066308210](https://github.com/fraware/lean-project-evidence/actions/runs/50066308210), plus later `flagImage_eq_decoder` | 19 Lean declarations including `rawProgramGuard_iff`; no `sorryAx`. |
| Machine-word shape, slot indexing, read-only word slice and row scan | [50121907336](https://github.com/fraware/lean-project-evidence/actions/runs/50121907336) | 8 Lean declarations, including `wordAdmission_iff`; no `sorryAx`. |
| Mathematical equivalence of exact compiled power-of-two idioms | [50234522914](https://github.com/fraware/lean-project-evidence/actions/runs/50234522914) | 7 Lean declarations for baseline XOR and Haswell POPCNT arithmetic models; no `sorryAx`. |
| Little-endian byte-slice refinement, bounded addresses, stack separation, outer scan | [50462503140](https://github.com/fraware/lean-project-evidence/actions/runs/50462503140) | 9 Lean declarations including `byteAdmission_iff`, `rootTail_exact` and `rootCounter_inc`; no `sorryAx`. |
| Conditional complete abstract admission via fail-closed row loads and the native-root scan model | [50463536165](https://github.com/fraware/lean-project-evidence/actions/runs/50463536165) | 2 Lean declarations, `checkedRow_exact` and `abstractNativeAdmission_iff`; no `sorryAx`. The gate builds all imported parent proof modules under strict checks. |
| Opcode-dispatch prefix and shared `zero_from` iterator contract | [50469044278](https://github.com/fraware/lean-project-evidence/actions/runs/50469044278) | 12 Lean declarations; no `sorryAx`. Baseline XOR and Haswell POPCNT gates, nonzero BSF/TZCNT scan result, unsigned opcode bound, exact six-target map, iterator index safety, zero-scan characterization and empty range are kernel checked. Both linked profiles match the pinned dispatch block and identical 115-byte iterator helper; four instruction-valid corruption controls per profile are rejected. |
| Original XOR/MUL/JUMP and SET handler predicates, whole-object pinning and DEREF-to-iterator linked call | [50472144820](https://github.com/fraware/lean-project-evidence/actions/runs/50472144820) | **10 additional Lean declarations**, including `sharedOpcode_decoder` and `setOpcode_decoder`, all kernel checked with standard axiom allowlist and no `sorryAx`. The two independent CI jobs passed. The full original row-closure hashes are pinned for both profiles; nine shared-slot and eight SET-slot comparisons, their address recipes and bounds/rejection branches, shared success return, and original DEREF-to-iterator linked call target are checked. Ten instruction-valid mutations across the two profiles were rejected. |
| Original DEREF mode and helper range | [50473586631](https://github.com/fraware/lean-project-evidence/actions/runs/50473586631) | **8 kernel-checked declarations** including `nativeDerefMode_eq_guard`, `nativeDerefEntry_eq_decoder`, and `derefHelper_index_safe` under the standard axiom allowlist. Two native profiles passed exact 101-byte block and iterator-call checks, 16 valid-encoding mutation controls, and 35,770 targeted calls each (1,533 acceptances per profile). |
| Inlined KECCAK flags and spare slot | [50474044333](https://github.com/fraware/lean-project-evidence/actions/runs/50474044333) | **4 kernel-checked declarations** including universal 64-bit `inlineKeccakFlag_eq_model`. Pinned SWAR baseline and POPCNT Haswell original blocks; no relocations in either block; two profiles passed 16 valid-encoding mutations and 36,358 targeted calls each (99 acceptances per profile). |
| Exact 143-byte root-loop and Rust ABI structural audit | [50474310426](https://github.com/fraware/lean-project-evidence/actions/runs/50474310426) | Both original x86-64/Haswell roots pinned by SHA, slice arguments, stack captures, shape tests, callee call, AL return/loop and saved-register epilogue checked. Two profiles passed 16 valid-encoding mutation controls and the 33,810-call native campaign each. No additional Lean declarations or ISA execution theorem. |
| Full original admission object linked and compared against source-level oracle | [50120800115](https://github.com/fraware/lean-project-evidence/actions/runs/50120800115) | Root, row closure, and iterator helper code sections extracted and matched outside specified relocation fields; **33,810 native calls per CPU profile**, including **8,845 accepted inputs** each, with no disagreement. |
| Relocation-resolved six-opcode jump table | [50462476291](https://github.com/fraware/lean-project-evidence/actions/runs/50462476291) | All six linked table targets land on original closure instruction boundaries on both CPU profiles. |
| Pinned jump-target map and in-bounds corruption control | [50462712259](https://github.com/fraware/lean-project-evidence/actions/runs/50462712259) | Exact six-entry mapping checked for both profiles; a DEREF-to-XOR mutation with a valid target instruction was rejected by the checker for both profiles. The 33,810-call native campaign also passed again per profile. |

The new two-job native/Lean gate at commit `50748be5200e0c032c9c4dbfdfc0c636a26249c8` archives `native-handlers-contract`, artifact ID `17303401460`, with ZIP digest `sha256:76a81bc0781023ea653e976db514db08263c55effc8fa1e2cabd337e07638f5d` (run `50472144820`). The pinned whole closure SHA-256 values are `f9d4f7de1354adeab1a34d2150a99d1c712cfa6a16a5a2e68fc192aef1bafcf7` for x86-64 and `3a364345fd108521ea97c5975f50d164b0887b98a9e018c4caba00abcd27b05c` for Haswell. Both native profiles again passed 33,810 calls and 8,845 accepted inputs, with zero observed disagreements. Five additional native corruption controls per profile were rejected.

The native linked closure has 1,040 bytes (x86-64) or 951 bytes (Haswell); the root is 143 bytes for each CPU, and the directly reached iterator helper is 115 bytes. These are object-code sections, *not* full linked/deployed verifier binaries. The jump table is checked after linkage, using the relocated RIP-relative address and actual ELF program-header mapping, rather than zero-filled object displacements. The helper has pinned object hash `6d04c07c1aedc872798ce6b0976954e590e52e3bc76176211d57476a497a7d67` in both profiles. Its recognizer checks range initialization, `slot * n + pc`, the bounds-panic edge, zero comparison, early exit, stride update, cursor store and Boolean return convention. Artifact `native-dispatch-contract` from run `50469044278` has digest `sha256:6c279f447f223fa2e6880ae4ccc4a5918c8eb1edf3097dfa9b9fcbfbfe24aa9c`.

Opcode target offsets in the row closure:

| Opcode | x86-64 | Haswell |
|---|---:|---:|
| XOR 0 | `0xbb` | `0xb7` |
| MUL 1 | `0xbb` | `0xb7` |
| SET 2 | `0x1ac` | `0x1a8` |
| DEREF 3 | `0x36b` | `0x312` |
| JUMP 4 | `0xbb` | `0xb7` |
| KECCAK 5 | `0x290` | `0x28c` |

## Proof obligations still open

The all-family model in `research/ethereum-admission-full-20261219/ResearchFullRows.lean` is a candidate composition of the six source-level handler predicates with the already verified `abstractNativeAdmission_iff`. The first gate [50474033614](https://github.com/fraware/lean-project-evidence/actions/runs/50474033614) failed on a Lean heartbeat limit from expansive 16-slot simplification; its replacement uses explicit Boolean congruence, and [50474454587](https://github.com/fraware/lean-project-evidence/actions/runs/50474454587) is pending at this writing. This is not counted as verified.

1. **Native-machine binding:** the dispatch block and iterator helper now have exact structural recognizers plus kernel-checked arithmetic contracts. A full x86-64 ISA-semantics refinement is still absent. The six handler bodies, their slot loads and conditions, the helper call-site state, ABI, stack and memory separation, pointer provenance, and root/row-closure composition must still be shown to implement the abstract model. Exact branch bytes, target addresses, helper hash and object matching do not by themselves prove instruction semantics or handler semantics.
2. **Rust/source semantics and deployment:** a validated correspondence from the unchanged Rust implementation to a specific linked executable (including code generation/build features and linker/LTO configurations) is absent. The native experiment compiles an isolated verifier object and invokes the private function through a research-only external symbol. No proof covers deployed binaries.
3. **Upstream acceptance:** no upstream change, PR, maintainer review, or deployment is claimed.

**Scientific boundary:** The theorem `wordAdmission_iff` and byte-slice refinement establish an image characterization **for the specified immutable, aligned, well-mapped model**. The object campaigns are empirical and structural. Neither alone entails universal native or deployment correctness. All CI scripts, proof sources, exact byte hashes and prior failure investigations stay on the research branch for independent reproduction.

For the exact root, row-closure and iterator-helper ABI, machine-state assumptions and next actionable proof goals, see [the executable-refinement plan](ethereum-native-execution-proof-plan-20261219.md).

## Next decision

The previously audited source/abstract chain and the independent DEREF/KECCAK handler models are now kernel checked: **79 focused Lean declarations across nine proof gates**. A separate eight-declaration all-six-family composition proof is under CI review and is excluded until its own gate passes. Conditional on the dispatch result, `sharedOpcode_decoder` characterizes the source-level XOR/MUL/JUMP handler, and `setOpcode_decoder` characterizes SET. LLVM has inlined their zero scans: **XOR/MUL/JUMP checks slots 7..15 directly, SET checks slots 8..15 directly**. The 115-byte iterator helper is reached from the DEREF-specific handler, not from either inlined path. The byte recognizer and original object SHA-256 pin the inspected compiler artifact, yet a full x86-64 ISA execution theorem is still absent. The abstract admission model uses a classical decision for its mathematical shape proposition; it is not a native executable decoder.

The next proof campaign is **DEREF**, then **KECCAK**, followed by the composed native row and root contract. The exact outstanding obligations are:

1. **DEREF:** prove the three accepted mode pairs at slots 7 and 8 against `derefGuard`, verify both mode branches and their early rejection, and establish the exact helper call argument and return-state contracts for `zero_from(9)` using the linked 115-byte helper.
2. **KECCAK:** connect the native arithmetic and bit-test instructions for slot 14 to the already-proved `flagModel_eq_decoder`, then prove the slot-15 zero check. Cover baseline SWAR and Haswell POPCNT builds separately.
3. **Machine correspondence:** construct a compositional x86-64 operational-semantics proof, including instruction decoding and condition flags, stack/callee-saved registers, memory/pointer separation and panic unreachability. Prove the linked call/return paths implement `checkedRow`, then link the 143-byte outer loop to `abstractNativeAdmission_iff`.
4. **Deployment and adoption:** identify a concrete production build and compare artifacts and feature flags, obtain independent upstream review, and pursue a narrowly scoped upstream contribution only after the remaining trust assumptions are explicit.

This campaign adds mathematical and artifact evidence; it does not certify the deployed Ethereum verifier.
