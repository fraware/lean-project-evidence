# Stable frequency sorting in native preparation

## What the proof establishes

[StableSort.lean](StableSort.lean) imports the [ordered grouping proof](Grouping.lean). A grouped entry holds an unsigned 64-bit key and the full vector of local positions. The frequency is the length of that vector. Two different keys routinely have equal frequencies.

The contract Stable key xs ys specifies three observable properties. The output is a permutation of the entire input records. Its frequencies are nondecreasing. For every frequency n, filtering the input and output to that frequency yields identical lists, including payloads and relative order.

1. **reference_stable** proves the contract for Lean mergeSort for every type in Type and every natural-valued key function. It uses Lean's insertion decomposition for mergeSort to show that all records placed ahead of the newly inserted head have strictly smaller frequency.
2. **stable_unique** proves that two outputs meeting the contract on the same input are identical. In nonempty lists, sortedness and permutation force equal head frequencies. The equal-frequency subsequences then force equality of the complete head records. Removing those heads preserves the induction hypotheses.
3. **sort_eq** transports the result through decoding of position words. Sorting the UInt64 vectors first agrees with decoding first and sorting the natural positions. **block_eq** specializes this to any proposed output for one block of at most 8,192 words.
4. **prepared_eq** quantifies over every total list sorter satisfying the contract on every entry list. Substituting it into the ordered-map preparation preserves the entire output of NativeVm.Model.prepare for every finite bytecode list. The header, IV, chunking and packing operations use the reference definitions.
5. **ascending_ties** proves strict ascending unsigned key order inside every frequency class of the ordered-map input after a stable sort. **stable_of_order** proves the converse given permutation and nondecreasing frequencies. Thus a second implementation has a direct criterion based on the pair (frequency, unsigned key).
6. **unstable_witness** proves the insufficiency of permutation and frequency ordering alone. For keys 1 and 2, each appearing once, swapping their records preserves those properties and disagrees with the reference.

## Rust boundary

The [pinned leanVM caller](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/program.rs#L136-L145) sorts by position count after BTreeMap traversal. The [Rust 1.100.1 source](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/alloc/src/slice.rs#L199-L254) specifies stable ascending order and calls stable_sort with a strict comparison on extracted keys. Earlier grouping evidence documents ascending map traversal.

The Lean theorem assumes a sort contract for its abstract sorter. Rust evidence consists of source inspection and execution of the extracted grouping and sorting statements. Connecting actual Rust library calls to this contract for every normally returning execution is open. The proof does not formalize driftsort, Rust allocation and failure behavior, compiler correctness or the physical machine entry. No upstream change or deployment.

## Tests

[sort_tests.py](sort_tests.py) compares both pre-sort and post-sort records. Python builds a dictionary of positions and sorts by (frequency, unsigned key). Lean executes P51.collect and P51.members. The Rust probe extracts the original statements, snapshots the ordered map entries, then executes the original sort or a mutation. It compiles with optimization and fatal warnings. Empty output, case-count drift, any original mismatch or incorrect mutation counts fail CI.

The 1,123 distinct test inputs consist of 1,093 profiles and 30 additional cases. Profile widths range from zero to six with every multiplicity in {1,2,3} on a fixed sequence of keys spanning the high bit. Each profile uses one deterministic arrangement. The other cases include descending keys and patterned full blocks for 15 key widths. The sample exhausts those profiles, not all bytecode arrangements.

Reversing the input immediately ahead of sorting changes the result exactly when a frequency class has at least two records. Descending frequency changes it exactly when there are at least two distinct frequencies. Independently counting those predicates over the input corpus predicts 1,107 and 1,088 mismatches. The inherited 143-case suite also reruns with its five controls. Treat the two suites separately because their inputs overlap.

## Replay

The [CI workflow](../../.github/workflows/ethereum-p52-stable-sort.yml) pins the source and build steps. Use the tested evidence commit with a disposable upstream checkout of leanEthereum/leanVM at 398ed7f6921d3a17551df57e1c3ac2c22eee2903 in upstream. After installing Lean 4.36.0, its project dependencies, Python 3 and Rust 1.100.1, run from the evidence root

```bash
set -euo pipefail
root=$PWD
p="$root/research/ethereum-p5-preparation-refinement-20261219"
cd upstream/formal/Proofs/lean_vm_asm
cp "$p/Grouping.lean" "$p/StableSort.lean" .
lake build +Bridge.NativeVm.Model.Program.Prepare
export LEAN_PATH="$PWD:$(lake env printenv LEAN_PATH)"
for name in Grouping StableSort; do
  lake env lean -DautoImplicit=false -DwarningAsError=true -o "$name.olean" "$name.lean"
done
python3 "$p/group_tests.py" "$root/upstream"
python3 "$p/sort_tests.py" "$root/upstream"
```

## Results

[CI run 50644592868](https://github.com/fraware/lean-project-evidence/actions/runs/50644592868) at [65ca174880c7ef59b45a02003a315e0f4d0e1f7c](https://github.com/fraware/lean-project-evidence/commit/65ca174880c7ef59b45a02003a315e0f4d0e1f7c) passed the eight P5.2 checks and the nine P5.1 checks. Each listed proof depends exactly on propext, Classical.choice and Quot.sound. In the 1,123-case comparison the original matched all cases. Reversed ties changed 1,107 outputs and descending frequency changed 1,088. Both mutations preserved all pre-sort entries. All six expected result lines in the 143-case regression suite matched.

[Workflow artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50644592868/artifacts/17373099261) • [Selected log lines](sort-checked.log) • [Evidence manifest](sort-evidence.json)

Next, prove equivalence of the Rust-style reverse fold and positional packing formula and lift it through complete and partial chunks. Track the Rust semantics obligations independently of these algorithm proofs.
