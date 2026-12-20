# P5.3 • Chunking, packing and counted recovery

## Claim

[Packing.lean](Packing.lean) replaces both reference chunking operations with a front-splitting list iterator, keeps positions as UInt64 words through sorting and writes groups using a left fold over reversed positions. The source of the model is [leanVM program.rs](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/program.rs#L129-L149). The specification is [NativeVm.Model.prepare](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/NativeVm/Model/Program/Prepare.lean).

**candidate_eq** is unconditional for all finite lists of UInt64. It proves exact word-list equality for the executable Lean candidate, using the P5.1 ordered grouping model, the sorting implementation witnessed by P5.2, and the original Lean IV. **prepare_eq** permits any total sorter satisfying the P5.2 stability contract. These results concern functional output. The length field is modular on both sides. Exact recovery of the original raw count uses the separate hypothesis that the input length is below 2^64.

## Proof structure

* **slices_eq** covers every positive chunk width, represented by its predecessor. Empty input emits zero chunks. On a nonempty input, retain the first item, split off up to the remaining width, and continue with the suffix. This models the output sequence of [Rust Chunks::next](https://github.com/rust-lang/rust/blob/20ddd01716a87c0fcf06ae4752d85a4abc15bcdf/library/core/src/slice/iter.rs#L1499-L1512). Lean splitAt truncates at the available length. Rust explicitly takes the minimum.
* **pack_ref** proves reverse-fold equivalence with the reference fold for arbitrary word lists by a fold identity and a round trip through Nat. **encode_eq**, **block_eq**, **prepare_eq** and **candidate_eq** lift it through position chunks, group headers and bytecode blocks. Equality of modular operations alone would permit shared truncation.
* **value_bound** and **pack_exact** establish the independent natural-number interpretation. Write V([]) = 0 and V(p :: ps) = 65536 V(ps) + p. For k ≤ 4 and each p below 65536, the packed word has natural value Σ pᵢ 2^(16i), strictly below 65536^k. The proof bounds the suffix to three lanes, rules out truncation on the shift and uses disjoint low bits to replace OR by addition. Unused high lanes are zero.
* **read_pack** proves exact recovery with the [consumer's mask and shift](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Bridge/rustc_vm/vm/src/program.rs#L66-L78). **stream_roundtrip** extends this to every finite list of valid positions given its count. **packed_length** proves exactly floor((n + 3)/4) output words. **count_needed** exhibits the ambiguity of one zero versus two zero lanes. The decoder proves a left inverse on well-formed encodings. It is not a validator for hostile records.
* **entry_bounds**, **local_offset**, **member_count_exact** and **entry_roundtrip** derive the position and count premises from the actual ordered-map entries, stable sorting and the 8,192-word block limit. Each offset is below the local block length and below 8,192. The distinct member count and every occurrence count fit UInt64. **raw_count_exact** handles the separate input count.

## Implementation checks

[packing_tests.py](packing_tests.py) compiles the original pinned native_vm crate directly with optimized Rust 1.100.1, then invokes its public prepare function. [PackingVectors.lean](PackingVectors.lean) compares the new candidate with the upstream Lean definition on the same input records. Python recomputes the count and entire body using positional arithmetic and independently reconstructs input words by repeated division and remainder. All four IV words are compared across Rust and Lean. The Python arithmetic oracle starts at the count field and makes no IV claim.

The corpus contains 167 distinct inputs. It extends the earlier 131 vectors with 17 runs of a single repeated key, 18 boundary examples at 8191–8193 and 16383–16385 words, and one descending list of 257 distinct keys. The boundary examples use all-zero, all-one and sparse maximum-word patterns. Direct lane theorems cover a wider range than these bytecode executions because local bytecode offsets are always below 8192.

Each mutation starts from the original source in a temporary directory. Every compiled output must match the predicted full record for that specific mutation, including unchanged IV. CI also checks every expected summary line. A crash or missing result fails the run. The two lane mutations reach the same number of inputs and have distinct expected outputs.

## Trust boundary

The Lean proofs check mathematical and fixed-width operations under the reported axioms. The Rust extraction and compilation in the test harness are empirical evidence. Open obligations include Rust iterator and library semantics, allocation and panic behavior, compiler and loader correspondence, Keccak implementation equivalence, publication of the prepared vector, and physical entry memory. Reusing the Lean IV leaves P5.4 open. The linked verifier, GDB trace and architecture evidence belong to P4. This experiment runs a standalone native library probe, with no change to upstream or deployment.

## Replay

Use the [workflow](../../.github/workflows/ethereum-p53-packing.yml) at the tested commit. Start with a disposable checkout of leanEthereum/leanVM at 398ed7f6921d3a17551df57e1c3ac2c22eee2903 under upstream in the evidence root. After installing Lean 4.36.0, its project dependencies, Python 3 and Rust 1.100.1, run

```bash
set -euo pipefail
root=$PWD
p="$root/research/ethereum-p5-preparation-refinement-20261219"
test "$(git -C upstream hash-object formal/Bridge/rustc_vm/vm/src/program.rs)" = c4101770d0c1930c0c6951e3329aa26427d41157
cd upstream/formal/Proofs/lean_vm_asm
cp "$p"/{Grouping,StableSort,Packing}.lean .
lake build +Bridge.NativeVm.Model.Program.Prepare
export LEAN_PATH="$PWD:$(lake env printenv LEAN_PATH)"
for name in Grouping StableSort Packing; do
  lake env lean -DautoImplicit=false -DwarningAsError=true -o "$name.olean" "$name.lean"
done
python3 "$p/packing_tests.py" "$root/upstream"
```

## Results

[CI run 50646909301](https://github.com/fraware/lean-project-evidence/actions/runs/50646909301) at [173f86a294010d1c3b99189aaf32d04517f891a6](https://github.com/fraware/lean-project-evidence/commit/173f86a294010d1c3b99189aaf32d04517f891a6) passed the 17 P5.3 checks, eight P5.2 checks and nine P5.1 checks. Each proof uses a subset of propext, Classical.choice and Quot.sound. The 167 original Rust outputs agreed with both Lean computations, and the Python decoder recovered every input from its count and body.

| Mutation | Outputs differing from the original |
| --- | ---: |
| Forward fold instead of reverse fold | 114 |
| Shift by 15 | 114 |
| Three positions per word | 37 |
| Occurrence count increased by one | 156 |
| Block width 8191 | 15 |

[Workflow artifact](https://github.com/fraware/lean-project-evidence/actions/runs/50646909301/artifacts/17374552687) • [Selected log lines](packing-checked.log) • [Evidence manifest](packing-evidence.json)

The next independent obligation is the IV byte stream. Establish the exact domain tag, little-endian alignment, and final byte count before comparing Keccak absorption and padding.
