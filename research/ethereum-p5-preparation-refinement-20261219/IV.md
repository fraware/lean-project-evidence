# Native program preparation • IV and word-based Keccak-256

## Scope

[IV.lean](IV.lean) contains an executable Lean reconstruction of the initialization vector (IV) computation used in [program.rs](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/program.rs#L108-L146) and [keccak.rs](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/keccak.rs). It replaces the P5.3 candidate's direct call to the reference IV. The target is the pinned leanVM specification. Cryptographic security and implementation-level Rust semantics fall outside this theorem.

For every finite list xs of UInt64, P54.digest_bytes identifies the digest with Ethereum Keccak-256 of the nine ASCII bytes of `leanvm-v1` followed by the little-endian bytes of xs. P54.digest_eq connects this digest to the pinned fiatShamirIv. P54.prepared_eq transports that equality through the P5.3 candidate and establishes equality of every prepared word, including the header and body, with NativeVm.Model.prepare. These theorems use unbounded natural numbers for list sizes and indexing. Their conclusions concern model outputs. P5.0 separately gives a sufficient bound on the prepared count.

## Proof dependencies

1. **Indexed word callback.** P54.ivWord uses the Rust constants and zero-default indexing. P54.callback covers every index including out-of-range reads under the count guard. P54.stream_length proves that the buffer contains n + 2 words.
2. **Live bytes.** P54.tag_exact, stream_bytes and live_length establish the entire byte layout. Only the first 9 + 8n bytes are absorbed as data. The last seven bytes are zero. P54.held discharges both obligations of Native.Keccak.HoldsBytes. These zeros describe storage and are distinct from the padding applied by the sponge.
3. **Scalar rounds.** The executable scalar model uses column corrections, row indices, rotations, lane permutation and round constants. CI compares the model's 24 round constants and 25 rotations with [data.rs](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/data.rs). The proofs establish table equality, an index bound, equality of linear steps and rounds, and equality of the complete permutation for all 25-lane states. The model shares the upstream lane access and rotation definitions and models updates functionally. It does not formalize mutable Rust arrays or the rotate_left intrinsic.
4. **Absorption and padding.** blocks_eq, pad_eq, sponge_eq and digest_words relate the functional word computation to the upstream word sponge. They cover XOR of 17 lanes per block, Ethereum's 0x01 suffix and the final 0x80 byte. For this tag length the tail is always congruent to 1 modulo 8, including when both padding operations touch the same lane. P54.arithmetic proves bounds for n + 2, the byte length and the maximum final-block index, plus the tail properties under n ≤ 2^34.
5. **Composition.** The upstream [keccak256Words_eq](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Proofs/lean_vm_asm/NativeRustcVm/Keccak/Words.lean#L83-L89) is imported and applied to the proved callback and storage witnesses. It supplies the existing word-to-byte sponge proof. The workflow rechecks the [upstream layout helpers](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Proofs/lean_vm_asm/NativeVm/Equiv/Verify.lean#L35-L112) as a source slice in the IVLayout namespace after checking the exact Git blob. This avoids compiling the unrelated execution-equivalence proof. The extracted text is archived for inspection.

## Executable evidence

The 68 distinct inputs cover lengths 0 through 50, larger boundaries through 1,024 words, isolated high bytes and repeated extreme values. All 17 possible byte-length residues modulo 136 for this IV are exercised. The test corpus is finite.

[IVVectors.lean](IVVectors.lean) compares the new candidate with the upstream Lean preparation. [iv_tests.py](iv_tests.py) checks the modeled word callback byte for byte, including the zero suffix, then compares every prepared word with the original Rust crate compiled for the Linux runner. The Rust probe invokes the public prepare function. It does not instrument the internal Rust callback. The independent digest checks use full 32-byte values in little-endian lane order.

[iv_answers.py](iv_answers.py) generates four columns of [known answers](iv-answers.txt) using OpenSSL's KECCAK-256, with an empty-message check. The columns correspond to the canonical message, a changed tag, an omitted final storage word replaced by zero, and suppressed high bytes from bytecode words. A fifth control uses Python hashlib.sha3_256 to predict the exact result of changing the suffix to 0x06. Each mutant starts from the original files. The body and count must stay unchanged, even for the altered digests. Test failures, empty output, missing vectors and unexpected counts fail CI.

Dropping the final storage word removes only one live byte. On empty bytecode that byte is the final tag byte. Dropping each carried high byte instead preserves the complete tag. Both mutations affect 59 cases. Their exact outputs are checked separately.

## Replay

The [workflow](../../.github/workflows/ethereum-p54-iv.yml) contains all pins and commands. Use the tested evidence commit and a clean checkout of leanEthereum/leanVM at 398ed7f6921d3a17551df57e1c3ac2c22eee2903 under upstream. The build uses Ubuntu 24.04, Python 3, Rust 1.100.1, the upstream Lean 4.36.0 project and mathlib cache. Reproduce the layout extraction step before building IV. The standard job consumes fixed known answers and checks their SHA-256. To regenerate independently with an OpenSSL build supporting KECCAK-256, run from the evidence root in a disposable checkout

```bash
set -euo pipefail
cd research/ethereum-p5-preparation-refinement-20261219
openssl version
python3 iv_answers.py
echo 'dc45cf957c7bafa98925d8bece29320edc16c998a68da1c5d54eb507bd9242db  iv-answers.txt' | sha256sum -c
git diff --exit-code -- iv-answers.txt
```

## Remaining obligations

The hand-written Lean algorithm, upstream helpers, source pins, and finite Rust observations play different roles. The Lean kernel checks the stated equalities. There is still no machine-checked translation of the original Rust code, its iterators, standard library, mutable buffers, allocation or compiler. P5.5 needs a semantics for normally returning Rust executions and a checked relation to the model. P5.6 needs a proof of publication, lifetimes, memory and ABI obligations at entry. P4 linked-binary observations and upstream integration are separate. No upstream change or deployment.

## Results

[CI run 50648465721](https://github.com/fraware/lean-project-evidence/actions/runs/50648465721) at [83abcae857317abbbaad3048dfa45fce1b96afc1](https://github.com/fraware/lean-project-evidence/commit/83abcae857317abbbaad3048dfa45fce1b96afc1) passed the 19 P5.4 declaration checks and 34 P5.1–P5.3 checks. The combined axiom footprint is propext, Classical.choice and Quot.sound. The table equality uses no axioms. The original Rust output matched all 68 Lean records and independent IV answers. The alternative tag changed 68 digests, truncation changed 59, lost high bytes changed 59 and the SHA3 suffix changed 68. All predicted mutant values matched exactly. OpenSSL 3.5.10 produced identical answer-file hashes on two local generations.

[Workflow artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50648465721/artifacts/17375645718) • [Selected log lines](iv-checked.log) • [Evidence manifest](iv-evidence.json)
