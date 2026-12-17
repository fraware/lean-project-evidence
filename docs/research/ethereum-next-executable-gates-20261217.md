# Executable verification priorities after the baseline flag contract

Baseline: leanEthereum/leanVM 1dc254984ed1ec6e8256bced8fe210871df777e2. Kraken 6930e39c710ac5e5307612e985f97520858023ab. Verified evidence: machine status register and immutable run links. Scope: security-relevant correspondence of actual verifier code to the formal specification, with a path to maintained upstream contributions.

## P0: close the artifact trust boundary

The 147-byte baseline flag function has a kernel-checked machine contract, formal decoder composition, concrete host and stack witness, and a checked linked research ELF. A release consumer also contains the exact baseline bytes. Preserve the verified revisions; the joint certificate has its own independent gate. A concrete witness is not a formal model of the operating system loader. Separate the ELF virtual address, load bias, mapping, code immutability and executable permission claims.

Negative controls for the checker should include exact-byte mutation, branch displacement, altered instruction size, truncation, appended bytes, symbol extent, executable segment permissions and relocations. Distinguish equivalent code encodings (which a semantic matcher might legitimately accept) from exact artifact identity (which must reject any changed byte).

## P0: extend the optimized target without weakening axioms

The upstream Cargo default target-cpu=native and the release experiment's Haswell and runner-native profiles generate the same 62-byte flag function; the current baseline theorem covers neither. This is the most valuable next executable-proof target.

1. Audit the exact optimized bytes and instruction/flag dependencies. The previously captured function contains POPCNT, unsupported in the inspected pinned Kraken syntax and semantics. Check current upstream ownership before adding support. Separate semantic correctness of POPCNT, binary encoding coverage, symbolic executor soundness, and the final function contract.
2. Keep the hardware instruction model explicit. For the supported 32/64-bit register forms, prove the population count result and relevant flags according to the architecture semantics, including zero flag based on the source and clearing flags specified by the instruction. Account for all observable flags, register write width and unsupported encodings. Do not equate an arithmetic replacement with the machine instruction unless a checked refinement establishes it.
3. Check exact optimized artifact against the same formal flag image and decoder. Repeat strict axiom gate (no sorryAx or native-computation axiom), exact-byte and ABI verification, nonvacuity, and native differential tests.
4. An upstream immediate-BT decoder patch is a separate narrow contribution. The existing matcher supports immediate BitOffset operands and Kraken semantics already handle them; extend the byte decoder only for supported canonical register forms, reject memory and unrelated opcode groups, and test truncation/width/REX/ModRM boundaries. No new instruction semantics are needed for the observed BT encoding.

## P1: move beyond the flag predicate

The 19-declaration rawProgramGuard_iff proof characterizes the mathematical raw admission guard. The original Rust guard includes slice indexing, shift and power-of-two arithmetic, a bounded loop, and opcode/zero-spare checks. The compiled release diagnostic wrappers have different lengths and contain further calls; wrapper bytes are not a complete native admission implementation. A rigorous next study must identify an actual retained admission-code boundary (or prove the inlined path), build a bounded memory representation for the input slice with no overflow or wrap, establish loop invariants and return correctness, then compose with rawProgramGuard_iff. Separate Bytecode::new allocation/hash/grouping behavior from the pure admission predicate.

## P2: upstream review

Before publication or upstream PRs, obtain maintainer ownership/overlap confirmation, minimize the patch, include reproducible exact source pins and CI checks, and describe the trusted boundaries. The baseline result does not imply leanVM verifier soundness, cryptographic security or deployment correctness. No claim of upstream acceptance has been made.
