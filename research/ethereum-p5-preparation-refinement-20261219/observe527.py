"""Instrument and check an actual queued replay, with no supplied release selection."""
import json
from pathlib import Path
import sys


def instrument():
    start, _ = Path("src/replay.rs").read_text().split("// Input digits select success")
    def replace(src, old, new):
        if src.count(old) != 1:
            raise ValueError(old)
        return src.replace(old, new)
    start = replace(start, "impl<T> OnceLock<T>", "impl<T: 'static> OnceLock<T>")
    start = replace(start, "unsafe { (&mut *slot.get()).write(value) };",
                    """let inserted = unsafe { (&mut *slot.get()).write(value) };
                    on_write((inserted as &dyn std::any::Any).downcast_ref::<Vec<u64>>().unwrap());""")
    start = replace(start, "// scripted wait return", "// wait and wake rendezvous inside note")
    Path("src/queue.rs").write_text(start + Path("queue527.rs").read_text())


def proof():
    src = ["import Claim527Proof", "namespace P527.Native", "open P520 P522",
           "set_option maxRecDepth 32768", "set_option maxHeartbeats 32000000"]
    for mode, flag in [("fast", "false"), ("debug", "true")]:
        rows = [json.loads(line) for line in Path("evidence", mode+".rows").read_text().splitlines()]
        if any(len(r) != 9 or any(type(v) is not int or v < 0 for v in r) for r in rows):
            raise ValueError("malformed rows")
        fill, = [i for i, r in enumerate(rows) if r[0] == 4]
        pub, = [i for i, r in enumerate(rows) if r[0] == 3 and r[5] == 0]
        use, = [i for i, r in enumerate(rows) if r[0] == 5]
        if not (fill < pub < use and rows[fill][1] == rows[pub][1] == 7 and rows[use][1] == 19):
            raise ValueError("wrong identity")
        if not any(r[0] == 2 and r[5] == 5 for r in rows[fill+1:pub]):
            raise ValueError("missing intervening queue")
        desc = Path("evidence", mode+".descriptor").read_text()
        if not (desc.startswith(f"fill={fill} words=1021460 ") and
                "same_slot=true same_base=true copy_rejected=true" in desc):
            raise ValueError("payload")
        def encode(row):
            return "⟨"+",".join(map(str,row))+"⟩"
        src += [f"def {mode}Use : Row := {encode(rows[use])}",
                f"def {mode}Rows : List Row := [",
                ",\n".join(map(encode, reversed(rows[:use]))), "]",
                f"theorem {mode}Accepted : check {flag} {mode}Use {mode}Rows = true ∧",
                f"    ordered ({mode}Use :: {mode}Rows) = true ∧",
                f"    marks ({mode}Use :: {mode}Rows) = [⟨{fill},7⟩] := by decide +kernel",
                f"theorem {mode}Linked : ∃ w a, Link {mode}Use {mode}Rows {fill} w a ∧ Claimed ({mode}Use :: {mode}Rows) ⟨{fill},w.tid⟩ := by",
                f"  obtain ⟨k,w,a,h,claim⟩ := P527.winning {mode}Accepted.1",
                f"  have eq := congrArg Fill.tick (List.cons.inj (h.one.symm.trans {mode}Accepted.2.2)).1",
                f"  change k = {fill} at eq", "  subst k", "  exact ⟨w,a,h,claim⟩",
                f"#print axioms {mode}Accepted", f"#print axioms {mode}Linked"]
        print("PASS 527", mode, "fill", fill, "release", pub, "use", use)
    Path("Captured527.lean").write_text("\n".join(src + ["end P527.Native", ""]))


if __name__ == "__main__":
    {"instrument": instrument, "proof": proof}[sys.argv[1]]()
