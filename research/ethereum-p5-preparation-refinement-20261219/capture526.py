"""Replay P4 record arithmetic with the original P516.Good definition."""
import hashlib
import json
from pathlib import Path

record = json.loads(Path("evidence/p4-patched-positive-entry.json").read_bytes())
guest = Path("fixtures/actual-guest.prepared.u64le").read_bytes()
digest = hashlib.sha256(guest).hexdigest()
expected = "d4ed1799edbbbf1d9eeb4eb4e65192a3d1002fb1295b4113b05c2a8ae648d203"
if not (digest == expected == record["expected_program_sha256"] == record["entry_program_sha256"]
        and record["verdict"] == 1 and record["input_buffers_unchanged"] is True
        and record["assembly_entry_reached"] is True):
    raise ValueError("unmatched P4 entry")
ctx = record["context_address"]
proof, size, base, n, *pub, scratch, count = record["context_words"]
if not (len(pub) == 4 and len(guest) == record["entry_program_bytes"] == 8*n
        and count == record["work_words"] and n == 1021460 and base % 8 == 0):
    raise ValueError("context mismatch")
if any(type(x) is not int or not 0 <= x < 2**64 for x in [ctx, *record["context_words"]]):
    raise ValueError("malformed words")
extents = sorted([(ctx, 80), (proof, size), (base, 8*n), (scratch, 8*count)])
for (p, width), (q, _) in zip(extents, extents[1:]):
    if p + width > q:
        raise ValueError("intersecting regions")
text = Path("Arena516.lean").read_text()
defs = text[text.index("abbrev ApartN"):text.index("def ledger")]
Path("Capture526.lean").write_text(f"""import Std
namespace P516
{defs}
end P516
namespace P526
open P516

-- Only arithmetic uses the captured constants. Capacity is unobserved.
theorem recordedRanges (capacity : Nat)
    (fit : {base} + 8 * capacity < 2^64) :
    Good {ctx} {proof} {size} {base} capacity {scratch} {count} := by
  unfold Good ApartN
  omega

theorem recordedSpan :
    {n} * 8 = {len(guest)} ∧ {base} % 8 = 0 ∧
    Good {ctx} {proof} {size} {base} {n} {scratch} {count} := by
  exact ⟨rfl,rfl,recordedRanges _ (by decide +kernel)⟩

theorem rejectOverlap :
    ¬ Good {ctx} {proof} {size} {base} {n} {base} {count} := by
  unfold Good ApartN
  omega

#print axioms recordedRanges
#print axioms recordedSpan
#print axioms rejectOverlap
end P526
""")
print("PASS 526 P4", n, "words", digest)
