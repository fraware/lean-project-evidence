# Ordered grouping in native program preparation

## Research question

For every finite bytecode list, does replacing the upstream Lean definition of grouping with a single scan into an ordered map preserve **every prepared word**? This isolates the grouping algorithm used by [program.rs, lines 136–141](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/program.rs#L136-L141).

## Scope of the proof

[Grouping.lean](Grouping.lean) imports the original [NativeVm.Model.prepare](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/NativeVm/Model/Program/Prepare.lean). The executable alternative uses Std.TreeMap UInt64 (List UInt64), appends to position lists and consumes the map in key order. All rows use zero-based local positions. The following claims concern these Lean definitions.

* **lookup_fold and domain_fold** quantify over arbitrary starting maps and row lists. For any nonzero key, the result appends precisely the matching positions to the previous list in encounter order. The domain grows exactly by the nonzero keys. Starting from an empty map excludes zero.
* **domain, keys_eq and grouping** establish equality of the complete ordered entry list with the filter-based reference, including multiplicity and original position order. Key equality follows from sortedness, distinctness and equality of membership. The proof uses the actual TreeMap traversal.
* **position_fits and decoded_grouping** show that in a block of at most 8,192 words, each local position fits in 16 bits and survives conversion through UInt64. The shorter final block is included. This claim concerns positions, not the entire packing operation.
* **members_eq** applies the upstream frequency sort to the decoded entries and obtains blockMembers. Both sides use Lean mergeSort. Rust's stable sort is a separate correspondence question.
* **grouped_prepare_eq** lifts the replacement through all 8,192-word chunks for any finite list, including empty input. The IV, header, block boundaries, frequency sort and packing operations use the reference definitions. The theorem preserves the P5.0 size inequality by rewriting. It does not assert that every size is machine-admissible.

## Source correspondence and trust

The following mapping records the operations assumed for normally returning Rust calls. The links point to the Rust 1.100.1 source revision. Source review and tests support this mapping. The Lean kernel checks the algorithm expressed in Lean. It does not check the translation from Rust, the Rust standard library, compiler or machine execution.

| Rust operation | Lean interpretation | Evidence |
| --- | --- | --- |
| enumerate then filter | zipIdx and skip zero during push, preserving offsets | [Enumerate](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/core/src/iter/adapters/enumerate.rs#L79-L84) |
| entry and or_default | read existing list or empty default | [Entry](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/alloc/src/collections/btree/map/entry.rs#L363-L368) |
| position as u64 and push | convert and append one word | [Vec](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/alloc/src/vec/mod.rs#L962-L966) |
| into_iter and collect | complete traversal in unsigned ascending key order | [BTreeMap](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/alloc/src/collections/btree/map.rs#L1884-L1890) |

The bridge assumes iteration over each original slice in order, unsigned comparison, successful allocation, ordinary collection semantics and faithful code generation. Failure, unwinding, resource cost and concurrent publication are outside the claim. Lean list append has different performance characteristics from Vec::push.

## Reproduction

Use the [dedicated workflow](../../.github/workflows/ethereum-p51-grouping.yml) at the tested commit on Ubuntu 24.04 with Python 3, Rust 1.100.1 and Lean 4.36.0. Use a disposable upstream checkout at 398ed7f6921d3a17551df57e1c3ac2c22eee2903 under the evidence root. After dependency setup, run from that root

```bash
set -euo pipefail
root=$PWD
p="$root/research/ethereum-p5-preparation-refinement-20261219"
test "$(git -C upstream hash-object formal/Bridge/rustc_vm/vm/src/program.rs)" = c4101770d0c1930c0c6951e3329aa26427d41157
cd upstream/formal/Proofs/lean_vm_asm
cp "$p/Grouping.lean" .
lake build +Bridge.NativeVm.Model.Program.Prepare
lake env lean -DautoImplicit=false -DwarningAsError=true -o Grouping.olean Grouping.lean
export LEAN_PATH="$PWD:$(lake env printenv LEAN_PATH)"
python3 "$p/group_tests.py" "$root/upstream"
```

The Python harness copies the exact grouping and sorting lines into a temporary Rust function and uses std's re-exports of the collections. It compares all keys, counts and offsets against executable Lean, using an unambiguous length-prefixed decimal representation. The harness clones the ordered entries to record the first result and runs the original sort_by_key line to record the second result. The second Lean output uses P51.members. The new clone is test instrumentation. Rust warnings are fatal. It neither invokes the full verifier nor reuses the P4 binary. P5.0 separately tests the full Rust preparation. The 143 cases include all 121 lists of length 0 through 4 over {0,1,2}, nine patterned inputs, three extreme full blocks and ten seeded inputs. Some cases share a length. Each mutation starts from the original region. Build and runtime failures fail the test.

## Results and limitations

[Final CI](https://github.com/fraware/lean-project-evidence/actions/runs/50642816451) at [a2dbd081690c3fdda9e10d8833d4f2271406542a](https://github.com/fraware/lean-project-evidence/commit/a2dbd081690c3fdda9e10d8833d4f2271406542a) checked all nine declarations under exactly propext, Classical.choice and Quot.sound. Changing append to prepend left an unsolved lookup goal. The [archive](https://github.com/fraware/lean-project-evidence/actions/runs/50642816451/artifacts/17372618504) contains the proof, deliberate failure and test transcripts. [Selected log lines](grouping-checked.log) and [manifest](grouping-evidence.json) preserve the results beyond artifact retention.

| Change | Grouping differences / 143 | After frequency sort / 143 |
| --- | ---: | ---: |
| Original | 0 | 0 |
| Reverse entries immediately ahead of stable sort | 0 | 44 |
| Filter out one instead of zero | 130 | 130 |
| Increase each position by one | 137 | 137 |
| Prepend each position | 89 | 89 |
| Descending key traversal | 82 | 44 |

Frequency sorting masked 38 instances of the descending traversal change. Testing both stages identified those differences. The tie control changes input order just ahead of sorting. It does not replace Rust's sorting implementation.

An intermediate run (50642511888) returned success with empty differential output because the expanded script lacked its main call. Exclude that run from test evidence. The final workflow invokes main and checks all six exact lines against counts independently derived using Python dictionaries and stable sorting over the same corpus. Run `python3 audit_counts.py` from this directory to reproduce the predicted counts. Empty output fails the comparison. The script checks aggregate counts. The primary harness compares complete records case by case.

The next proof target is stable frequency ordering under a specified sort contract. The source-to-model bridge for the Rust loop is still open. No upstream change or deployment.
