"""Audit downloaded P5.38 evidence without running binaries. Python 3.10+."""
from pathlib import Path
import hashlib
import json
import re
import sys
import zipfile

def check(ok, reason):
    if not ok:
        raise ValueError(reason)

def audit_native(read):
    prior = None
    physical = read("physical538.log")
    for i in range(2):
        e, s, p = [json.loads(read(f"{key}.{i}.json")) for key in ("entry", "once", "platform532")]
        check(e["verdict"] == 1 and all(e[k] for k in (
            "assembly_entry_reached", "callee_saved_preserved", "direction_flag_preserved",
            "input_buffers_unchanged")), "return")
        check(p["sha256"] == e["linked_library_sha256"] == read("p4-elf-sha256.txt").split()[0], "ELF")
        check(p["pc"] == e["entry_pc"] and p["rsp"] == e["entry_rsp"] and
              p["rdi"] == e["context_address"] and p["ret"] == e["return_pc"] ==
              int.from_bytes(bytes.fromhex(p["retBytes"]), "little"), "registers")
        check(p["areas"]["stack"] == [p["rsp"] - 18768, 18776] and
              re.fullmatch("[0-9a-f]{64}", p["stackDigest"]) and
              f"physical stack {i} bytes=18776 missing byte rejected" in physical, "stack record")
        check(p["words"] == e["context_words"], "context")
        ptr, count = p["words"][2:4]
        check([ptr, count*8] == p["areas"]["program"] and
              count*8 == e["entry_program_bytes"] == 8171680, "program range")
        check(e["entry_program_sha256"] == e["expected_program_sha256"] ==
              read("witness538.log").split()[-1], "program digest")
        observations = [s["start"], *s["hits"], s["end"]]
        check(all((r["pid"],r["thread"],r["address"]) ==
                  (p["pid"],p["thread"],s["start"]["address"]) for r in observations), "occurrence")
        final = [1150976, ptr, count, 0]
        words = [r["words"] for r in observations]
        check(words[-1] == final, "descriptor")
        if i == 0:
            check(words[0] == [0,0,0,3] and final[:-1]+[1] in words[:words.index(final)]
                  and all(w == final for w in words[words.index(final):]), "cold publication")
            prior = s["end"]
        else:
            check(prior["pid"] == p["pid"] and prior["thread"] != p["thread"] and
                  prior["address"] == s["start"]["address"] and prior["words"] == final and
                  all(w == final for w in words), "warm reuse")
    check(physical.count("PASS 533 Kraken data state") == 2, "replays")
    print("PASS native metadata and logged replay outcomes")


def audit_formal(read):
    expected = {
        "Bind538": "pairsMap pairsEnd thread return bind kernelSpec",
        "Cuts538": "pairAt roundAt indexed",
        "Nested538": "callsSafe callsPlain leaf storesFit",
        "Chain538": "call immediate placed recover public snapshot",
        "Release538": "selected storage resolved caller",
        "Controls538": "controls",
    }
    allowed = {"propext", "Classical.choice", "Quot.sound"}
    for module, names in expected.items():
        log = read(module + ".log")
        check("sorryAx" not in log and "error:" not in log, module)
        for name in names.split():
            hit = re.search(r"\." + name + r"538' (?:depends on axioms:\s*\[([^\]]*)\]|does not depend on any axioms)", log)
            check(hit, name)
            if hit[1]:
                check({x.strip() for x in hit[1].split(",")} <= allowed, name)
    edges = re.findall(r"^EDGE (.+)$",read("Chain538.log"), re.M)
    requested = re.findall(r"^  edge538 ``(\S+) ``(\S+)",read("Chain538.lean"),re.M)
    check(len(set(edges)) == 26 and set(edges) == {a+" -> "+b for a,b in requested}, "dependencies")
    check(set(read("negative538.log").splitlines()) ==
          {"PASS rejected " + k for k in ("Bus","Limit","Value","Writer")}, "mutations")
    print("PASS formal logs, 26 direct dependencies, four mutations")

if __name__ == "__main__":
    manifest = json.loads(Path(__file__).with_name("P538.json").read_text())
    for name, audit in [("native",audit_native), ("formal",audit_formal)]:
        item = manifest[name]
        path = Path(sys.argv[1] if len(sys.argv)>1 else ".") / (str(item["run"])+".zip")
        check(hashlib.sha256(path.read_bytes()).hexdigest() == item["sha256"], name)
        with zipfile.ZipFile(path) as archive:
            check(archive.testzip() is None, name)
            audit(lambda key: archive.read(key).decode())
