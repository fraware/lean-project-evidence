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
| Full original admission object linked and compared against source-level oracle | [50120800115](https://github.com/fraware/lean-project-evidence/actions/runs/50120800115) | Root, row closure, and iterator helper code sections extracted and matched outside specified relocation fields; **33,810 native calls per CPU profile**, including **8,845 accepted inputs** each, with no disagreement. |
| Relocation-resolved six-opcode jump table | [50462476291](https://github.com/fraware/lean-project-evidence/actions/runs/50462476291) | All six linked table targets land on original closure instruction boundaries on both CPU profiles. |
| Pinned jump-target map and in-bounds corruption control | [50462712259](https://github.com/fraware/lean-project-evidence/actions/runs/50462712259) | Exact six-entry mapping checked for both profiles; a DEREF-to-XOR mutation with a valid target instruction was rejected by the checker for both profiles. The 33,810-call native campaign also passed again per profile. |

The native linked closure has 1,040 bytes (x86-64) or 951 bytes (Haswell); the root is 143 bytes for each CPU, and the directly reached iterator helper is 115 bytes. These are object-code sections, *not* full linked/deployed verifier binaries. The jump table is checked after linkage, using the relocated RIP-relative address and actual ELF program-header mapping, rather than zero-filled object displacements.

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

1. **Native-machine binding:** exact x86-64 opcode decoding, condition flags, branch paths, ABI, stack and memory separation, pointer provenance, panic reachability, iterator helper, jump-table data, and row-closure behavior must be shown to implement the abstract model. The six target addresses and object matching do not prove handler semantics.
2. **Rust/source semantics and deployment:** a validated correspondence from the unchanged Rust implementation to a specific linked executable (including code generation/build features and linker/LTO configurations) is absent. The native experiment compiles an isolated verifier object and invokes the private function through a research-only external symbol. No proof covers deployed binaries.
3. **Upstream acceptance:** no upstream change, PR, maintainer review, or deployment is claimed.

**Scientific boundary:** The theorem `wordAdmission_iff` and byte-slice refinement establish an image characterization **for the specified immutable, aligned, well-mapped model**. The object campaigns are empirical and structural. Neither alone entails universal native or deployment correctness. All CI scripts, proof sources, exact byte hashes and prior failure investigations stay on the research branch for independent reproduction.

## Next decision

The complete **abstract** correspondence is now kernel checked: 45 focused Lean declarations across the five proof gates, including the conditional theorem `abstractNativeAdmission_iff`, all limited to the approved standard axioms. The abstract admission model uses a classical decision for its mathematical shape proposition; it is not a native executable decoder. Next prove or explicitly assume-and-discharge the original row closure's native contract, including the six opcode handlers and the Rust iterator helper, then bind the exact linked object, ABI and memory to the abstract theorem. Only after establishing exact machine/software equivalence should an upstream security claim or PR be prepared.
