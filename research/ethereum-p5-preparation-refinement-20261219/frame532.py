"""Regenerate the literal platform certificates from a single native artifact."""
import hashlib
import json
from pathlib import Path
import struct
import sys


def require(cond, msg):
    if not cond:
        raise ValueError(msg)


def pairs(items):
    return "[" + ",\n   ".join(f"({a}#64,{n})" for a,n in items) + "]"


def generate(root):
    layout = json.loads((root / "layout532.json").read_text())
    elf = (root / "observed529.so").read_bytes()
    report = (root / "p4-elf-original-check.log").read_text()
    out = ["import Bridge.Elf.X64.Spec.Got", "namespace NativeRustcX64.Frame532",
           "set_option maxHeartbeats 6000000", "set_option maxRecDepth 8192"]
    records = []
    out.append("""
local instance (p : BitVec 64) (n : Nat) : Decidable (NoWrap p n) := by
  unfold NoWrap
  infer_instance

local instance (p : BitVec 64) (n : Nat) (q : BitVec 64) (k : Nat) :
    Decidable (Apart p n q k) := by
  unfold Apart
  infer_instance
""")
    for i in range(2):
        p = json.loads((root / f"platform532.{i}.json").read_text())
        e = json.loads((root / f"entry.{i}.json").read_text())
        records.append(p)
        bias, areas = p["bias"], p["areas"]
        require(p["sha256"] == e["linked_library_sha256"] == hashlib.sha256(elf).hexdigest(),"ELF")
        require(p["pc"] == bias + layout["entry"] == e["entry_pc"], "PC")
        require(p["rsp"] == e["entry_rsp"] and p["rdi"] == e["context_address"], "ABI")
        require(e["verdict"] == 1 and p["df"] == 0 and p["ret"] == e["return_pc"], "return")
        require(bytes.fromhex(p["retBytes"]) == struct.pack("<Q",p["ret"]), "return slot")
        words = p["words"]
        require(words == e["context_words"] and struct.pack("<10Q",*words) ==
                (root / f"ctx.{i}.bin").read_bytes(), "header")
        expected = {"context":[p["rdi"],80],"proof":words[:2],
                    "program":[words[2],8*words[3]],"work":[words[8],8*words[9]],
                    "stack":[p["rsp"]-18768,18776]}
        for name in ("proof","program","work"):
            buf = (root / f"{name}.{i}.bin").read_bytes()
            require(len(buf) == expected[name][1], name)
            if name == "program":
                require(hashlib.sha256(buf).hexdigest() == e["expected_program_sha256"],"guest")
        for name,(va,off,n) in layout["sections"].items():
            expected[name] = [bias+va,n]
            require(hashlib.sha256(elf[off:off+n]).hexdigest() == p["sections"][name],name)
        tables = []
        for label,offset,n in layout["tables"]:
            require(f"  rodata {label}: {offset:#x} ({n} B)" in report.splitlines(),"table")
            addr = bias + offset
            lo,size = expected[".rodata"]
            require(lo <= addr < addr+n <= lo+size, "containment")
            tables.append((addr,n))
        require(len(tables) == 22, "table count")
        for name in ("memcpy","memset"):
            slot = layout["got"][name]
            expected[name] = [bias+slot,8]
            target = layout["targets"][name]
            require(f"  code   {name}: {target:#x}" in report.splitlines() and
                    f"  got    {name}: {slot:#x}" in report.splitlines(), "checker")
            require(bias+target == p["targets"][name] and
                    struct.pack("<Q",bias+target) == bytes.fromhex(p["gotBytes"][name]), "GOT")
        require(areas == expected, "area binding")
        ranges = sorted((a,a+n) for a,n in areas.values())
        require(all(0 < a < b < 2**64 for a,b in ranges) and
                all(x[1] <= y[0] for x,y in zip(ranges,ranges[1:])), "ranges")
        rsp = p["rsp"]
        cp, st = (areas[k][0] for k in ("memcpy","memset"))
        ct, tt = (p["targets"][k] for k in ("memcpy","memset"))
        cb, tb = (list(bytes.fromhex(p["gotBytes"][k])) for k in ("memcpy","memset"))
        callers = [areas[k] for k in ("context","proof","program","work")]
        out.append(f"""
namespace Entry{i}
def callers : List (BitVec 64 × Nat) := {pairs(callers)}
def tables : List (BitVec 64 × Nat) := {pairs(tables)}
def areas := callers ++ tables

theorem separation :
    (∀ a ∈ areas, NoWrap a.1 a.2 ∧ Apart a.1 a.2 {rsp-18768}#64 18776) ∧
    (∀ a ∈ callers, ∀ b ∈ tables, Apart a.1 a.2 b.1 b.2) := by
  decide +kernel

-- Mapping and the bindings from the observed process into Kraken are explicit.
def Realizes : Prop :=
  ∀ [Labels] (m : MachineData),
    rspOf m = {rsp}#64 →
    Mapped m.dmem {rsp-18768}#64 18776 →
    gotAddr "memcpy" = {cp}#64 → gotAddr "memset" = {st}#64 →
    (Labels.label "memcpy").toBitVec = {ct}#64 →
    (Labels.label "memset").toBitVec = {tt}#64 →
    BytesAt m.dmem {cp}#64 {cb} →
    BytesAt m.dmem {st}#64 {tb} →
    StackOk m 18768 ∧ GotAt m 18768 areas ["memcpy","memset"]

theorem realize : Realizes := by
  intro labels m rsp map pc ps lc ls bc bs
  constructor
  · rw [StackOk,rsp]
    exact ⟨by decide +kernel,by decide +kernel,map⟩
  · constructor
    · intro l hl
      simp only [List.mem_cons,List.not_mem_nil,or_false] at hl
      rcases hl with rfl | rfl
      · rw [pc,lc,rsp]
        refine ⟨bc,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
      · rw [ps,ls,rsp]
        refine ⟨bs,?_,?_,?_⟩
        · unfold NoWrap; decide +kernel
        · unfold Apart; decide +kernel
        · decide +kernel
    · apply List.pairwise_cons.mpr
      refine ⟨?_,by simp⟩
      intro l hl
      have eq : l = "memset" := by simpa using hl
      subst l
      rw [pc,ps]
      decide +kernel

#print axioms separation
#print axioms realize
end Entry{i}""")
    a,b = records
    require(a["pid"] == b["pid"] and a["thread"] != b["thread"] and
            a["areas"]["program"] == b["areas"]["program"] and
            a["areas"]["work"] != b["areas"]["work"],"cross-call identity")
    out.append("end NativeRustcX64.Frame532")
    return "\n".join(out)


if __name__ == "__main__":
    print(generate(Path(sys.argv[1])))
