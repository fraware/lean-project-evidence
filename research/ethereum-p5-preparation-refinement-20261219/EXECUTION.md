# From the intended guest to the x86-64 execution verdict

20 December 2026 • Research evaluation • [leanVM revision](https://github.com/leanEthereum/leanVM/tree/398ed7f6921d3a17551df57e1c3ac2c22eee2903)

## Claim and scope

For a list of n UInt64 words, the pinned Lean preparation emits at most
5 + floor((n + 8191)/8192) + 3n words. The proof charges two metadata words per distinct nonzero key and at most one packed word per occurrence. Filtering out a selected key partitions the indexed rows. Both sorts preserve the length of the flattened encoding by permutation. Induction on the remaining input accounts for the partial block. The IV contributes four words regardless of its contents.

At n ≤ 2^30 this implies a prepared count below 2^32. The bound is sufficient. Inputs longer than this threshold need their own argument. Raw words and instructions are distinct units. The validator's 2^30 instruction ceiling corresponds to 2^34 raw words. The symbolic XOR construction in bounds.py is an arithmetic analysis with sampled structural checks. It is separate from the Lean proof.

[P5Execution.lean](P5Execution.lean) quantifies over a Kraken host, initial machine data, return address, areas, proof bytes, four public words, intended bytecode and observed words. It uses the following premises.

1. The upstream VerifyCorrect contract and AllPlaced. The [upstream root](https://github.com/leanEthereum/leanVM/blob/398ed7f6921d3a17551df57e1c3ac2c22eee2903/formal/Proofs/lean_vm_asm/VmAsm/X64.lean) provides NativeRustcVmX64.VmVerifier.verify_correct. [Upstream Lean CI](https://github.com/leanEthereum/leanVM/actions/runs/50411596561) passed the assembly proof job. The research build imports the statement and takes the contract as a parameter. It does not rebuild the assembly proof.
2. EntryPre for the observed words, equal prepared and observed lengths, and the canonical word at every modeled program address. P4 derives list equality from these witnesses. It would be circular to treat the canonical memory witness as a conclusion of this argument.
3. At most 2^30 input words, fewer than 2^32 proof bytes, sufficient work space, and AreasOk. These imply the successful count and area branch. No proof validity assumption enters the theorem.
4. StackOk, return-address bytes, read-only tables, caller separation from stack and tables, and correct GOT slots for memcpy and memset.

The modeled execution eventually returns at the supplied PC with RSP advanced by eight and RAX equal to the Boolean verdict of verifyWith on the intended program converted with K.ofLane, the public words and the proof. Saved, vector registers and direction flag are preserved as specified. SameOutside limits changes to the work and stack regions. This conclusion covers acceptance and rejection. Protocol soundness, ISA admission, surrounding aggregate checks and actual process termination fall outside the conclusion.

## Evidence chain

The final three P4 runs used the identical patcher Git blob d661a5821e7dc372012c49a93a8661d2908e93ee, checked at each logged checkout. The checked patcher targets aggregate.rs blob 1d0946c4276be37c102eeffd86c9f6c518591252.

| Observation | Evidence | Limit |
| --- | --- | --- |
| Rust release tests 3/3, rustfmt and Clippy | [13864c5](https://github.com/fraware/lean-project-evidence/actions/runs/50526033396) | Concurrent reuse sampled with eight callers |
| Linked instruction match, rejected byte change, positive aggregate and entry capture, two altered records rejected | [f1108a0](https://github.com/fraware/lean-project-evidence/actions/runs/50526292365) | One accepting x86-64 invocation |
| Three AArch64 identity tests | [a7c870a](https://github.com/fraware/lean-project-evidence/actions/runs/50526714595) | QEMU unit tests |
| Empty execution proof and removed guard controls | [earlier P4 candidate](https://github.com/fraware/lean-project-evidence/actions/runs/50525123798) | Separate revision |

The x86-64 SHA-256 in the build log is ec1441105ee06500752f763d88ffdcf642df3d6a1421f76fd43ce76fe00be2d5. The checker came from upstream run 50411596561. The independent fixture came from the successful [actual-guest job](https://github.com/fraware/lean-project-evidence/actions/runs/50495168217/job/155806260385), artifact 17312567177. That job reports 524,288 instructions, 8,388,608 raw words and 1,021,460 prepared words. The theorem at this raw size bounds the modeled output by 25,166,853 words. The fixture size is an empirical input to this calculation. Its prepared SHA-256 is d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203.

A separate numeric proof job in that fixture run failed. The [corrected geometry proof](https://github.com/fraware/lean-project-evidence/actions/runs/50496357224) uses a prior capture from 50494696273 and the same prepared digest. Its conclusions apply to that capture only. The final patched process has its own entry trace. The uploaded P4 evidence is a small archive of records. Use the build procedure for the binary. GitHub artifacts have finite retention.

## Integration decision pending

[PR #1094](https://github.com/leanEthereum/leanVM/pull/1094) is open at the pinned revision. Review discussion led to an opaque Prepared type. That change controls construction. The research guard checks a separate property, namely that the callback names the canonical guest slice by pointer and length. It rejects a content-identical copy. That policy is stricter than the theorem's equality of words and depends on a stable singleton allocation for this nonempty guest.

**Draft maintainer question.** Would you prefer the Linux proved aggregation path to enforce that the callback bytecode points to the same slice as unified_guest().stacked_bytecode(), or to support content-identical copies? We have a small caller patch and release tests for copied storage, changed words and concurrent cache reuse. Would a focused follow-up against the chosen base be useful?

Record a decision only with a maintainer permalink, scope and revision. Recheck any changed base. No upstream submission or deployment is implied.

## Open trust dependencies

The kernel result relies on Lean, imported declarations and the audited axioms. The empirical chain also trusts the source checkouts, compiler, executable matcher, debugger, fixture generator and loader. Universal refinement of the pinned Rust grouping, stable ties, chunking, packing, arithmetic and Keccak computation is open. The next proof obligation is to derive the canonical contents and length from a semantics of the original Rust preparation. Allocation lifetime, OnceLock publication, aliasing, physical memory, ABI and placement then need a verified mapping into the entry premises. Independent reproduction on a second host and an AArch64 linked execution would extend the evidence.

## Replay

Check out the research commit identified below and put a clean leanEthereum/leanVM checkout at upstream, pinned to 398ed7f6921d3a17551df57e1c3ac2c22eee2903. The [workflow](../../.github/workflows/ethereum-p5-size-audit.yml) is the authoritative recipe on Ubuntu 24.04 with Python 3, Rust 1.100.1, elan and the upstream Lean 4.36.0 project dependencies. Use a disposable checkout. From the research repository root after installing dependencies run

```bash
set -euo pipefail
root=$PWD
p="$root/research/ethereum-p5-preparation-refinement-20261219"
python3 "$p/bounds.py"
test "$(git -C upstream rev-parse HEAD)" = 398ed7f6921d3a17551df57e1c3ac2c22eee2903
cd upstream/formal/Proofs/lean_vm_asm
cp "$root/research/ethereum-p4-bound-program-caller-20261219/CallerBinding.lean" P4CallerBinding.lean
cp "$p"/P5*.lean .
lake build +Bridge.NativeVm.Model.Program.Prepare +Bridge.NativeVm.Entry +Bridge.VmAsm.Statement.X64
python3 "$p/differential.py" "$root/upstream"
export LEAN_PATH="$PWD:$(lake env printenv LEAN_PATH)"
for name in P4CallerBinding P5Size P5Execution; do
  lake env lean -DautoImplicit=false -DwarningAsError=true -o "$name.olean" "$name.lean"
done
```

The comparator compiles a fresh optimized Rust library directly from a temporary copy of the original crate source. It runs the public prepare function, separate from the final P4 shared library. Lean evaluates the imported model on the identical decimal input stream. The corpus exhausts lengths 0 through 4 over {0,1,2} and adds ten patterned inputs including high bits, ties and lengths 8191 through 8193. Each mutant starts from the original source. Compilation or execution errors fail the run. Only unequal output counts as mutation detection. The proof control substitutes True.intro at the point where the memory witness is used and checks for a type mismatch. This tests that proof application, not logical independence of the premise.

## Checked revision and diagnostics

Research commit [944e0c7234bb910aa61ea743fddefef8499eb5c7](https://github.com/fraware/lean-project-evidence/commit/944e0c7234bb910aa61ea743fddefef8499eb5c7) passed [both CI jobs](https://github.com/fraware/lean-project-evidence/actions/runs/50639010462). The [archived transcripts](https://github.com/fraware/lean-project-evidence/actions/runs/50639010462/artifacts/17372191665) include kernel, differential and withdrawn-witness diagnostics. See [manifest](evidence.json) and [selected log lines](checked.log).

Lean 4.36.0 reported exactly propext, Classical.choice and Quot.sound for P5.prepared_bound, P5.prepared_fits and P5Execution.intended_execution. The substituted witness failed with an application type mismatch. Five Python size tests passed.

| Preparation implementation | Inputs differing from Lean out of 131 |
| --- | ---: |
| Original | 0 |
| Changed tag byte | 131 |
| Changed zero filter | 126 |
| Reversed order ahead of stable sort | 36 |
| Reversed packing order | 86 |
| 8191-word blocks | 2 |

The original size audit failed on a malformed bytecode.rs Git ID. Source pins were checked against the exact upstream revision and corrected. Earlier Lean diagnostics included an unavailable field, unused simplification arguments and ambiguous memory predicates. The final candidate scopes memory imports to wordView and wd, uses the x86-64 ABI predicates and treats Lean warnings as errors.
