# P5 — universal native preparation refinement

See [P5.4 IV correspondence](IV.md) for the full Lean preparation candidate, Keccak proof dependencies and Rust controls. See [P5.3 packing](PACKING.md) for chunking, packing, counted recovery and implementation tests. See [P5.2 stable frequency sorting](STABLE_SORT.md) for the universal sort contract and its limits. See [P5.1 ordered grouping](GROUPING.md) for the universal Lean grouping substitution and its Rust tests. See [Execution audit](EXECUTION.md) for proof scope, CI results, reproducibility, integration status and open obligations.

## Pinned baseline

Upstream leanEthereum/leanVM PR #1094 at 398ed7f6921d3a17551df57e1c3ac2c22eee2903.

- Rust native preparation: formal/Bridge/rustc_vm/vm/src/program.rs, Git blob c4101770d0c1930c0c6951e3329aa26427d41157
- Lean model: formal/Bridge/NativeVm/Model/Program/Prepare.lean, Git blob d0c4dd541d069ea916ed9abb3d6f6cb3260d9fd0
- Entry contract: formal/Bridge/NativeVm/Entry.lean, Git blob 5935997223f3938f8aae3e855cd1e6219c6f4551
- Rust admission: crates/verifier/src/bytecode.rs, blob 84a278e9df32406edc245c03f501deac7130851b
- Validator constants: crates/verifier/src/layout.rs, blob f0d0618ae4ed034f66bb175d4184b73cc758d59b

This native preparation uses 8192-word blocks. The ordinary verifier Bytecode representation uses 16384-word blocks; PR #1136 is a separate prepared-bytecode design with different trust requirements. The representations must not be conflated.

## P5.0 prepared length

For an input containing n words, write b = ceil(n / 8192). A block containing ell words and d distinct nonzero values with positive frequencies c_i emits exactly 1 + 2*d + sum(ceil(c_i/4)) prepared words. Since d <= ell and sum(ceil(c_i/4)) <= sum(c_i) <= ell, block size is at most 1 + 3*ell. Summing the blocks and the fixed five-word header proves the mathematical inequality:

    len(Model.prepare(bytecode)) <= 5 + ceil(n/8192) + 3*n.

[P5Size.lean](P5Size.lean) works over the pinned model. [P5Execution.lean](P5Execution.lean) composes the bound with P4 and the upstream statement.

At n = 2^30 the upper bound equals 3,221,356,549 < 2^32, sufficient for the native verifier's prepared-word count test.

The original validator admits up to N = 2^30 instructions or n = 16*N = 2^34 stacked words. For the source-level XOR family with zero slots 0..2 and 7..15, opcode slot 3 = 1, and operand slots 4..6 equal to pc + 1, each operand block contains 8192 distinct nonzero values, each occurring once. The three operand regions alone serialize to

    3 * (N/8192) * (1 + 3*8192) = 9,664,069,632 > 2^32 words.

This is a symbolic counterexample to the universal implication that every structurally admitted bytecode has a native-admissible prepared length. No enormous program was allocated or run. It does not demonstrate a deployed vulnerability. The actual canonical guest from P4 is much smaller.

## Remaining proof gates


P5.1: Ordered map grouping and its substitution into the complete Lean preparation are kernel checked. The formal Rust semantics bridge is open.

P5.2: The stable sort contract implies reference equality for every input. The original Rust call was tested. Its formal library correspondence is open.

P5.3: The Lean candidate preserves all prepared words and supports exact counted recovery of every well-formed position stream. The IV uses the reference definition. Formal Rust refinement is open.

P5.4: The indexed IV callback, scalar permutation, padding and full Lean preparation are kernel checked against the pinned specification. The remaining Rust semantics work is P5.5.

P5.5: Prove that for every normally returning execution of the **original pinned Rust prepare**, the Vec's contents equal NativeVm.Model.prepare on the supplied input. State an actual Rust operational semantics or justified translation; conditional equality premised on a postulated Rust correspondence is not completion.

P5.6: Establish the actual caller's allocation, OnceLock publication, memory contents, aliasing, lengths, separation and full EntryPre. Build on P4's checked identity lemma. Explicitly prove machine-admissible lengths for the selected guest; do not infer them from the maximum input-admission bound.

P5.7: Discharge the remaining upstream x86-64/AArch64 verifier entry and placement premises against exact final linked artifacts and independently replay results.

Successful differential tests, source inspection, and executable memory captures are evidence of the tested configurations, not universal Rust-to-Lean or OS correctness proofs. Keccak and integer safety must be checked at their actual semantic boundaries.

## Reproduction

Run Python 3 (no third-party dependencies):

    python3 research/ethereum-p5-preparation-refinement-20261219/bounds.py

It executes five deterministic tests: exhaustive small inputs, large-block boundaries, exact tightness, source-level XOR family shape, and exact integer arithmetic. The source-pinned CI gate separately checks the original upstream file identities. The Python audit establishes only serialization-length facts.

The next step is a formal account of the original Rust preparation and the publication of its result at machine entry.
