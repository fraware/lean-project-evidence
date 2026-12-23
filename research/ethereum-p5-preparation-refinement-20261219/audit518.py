"""Audit downloaded P5.18 ZIPs without executing the archived binaries.

Run with Python 3.10+ and a trusted copy of the manifest. The directory
must contain <artifact name>.zip for each item in the evidence manifest.
"""
import argparse
from collections import Counter
import hashlib
import json
from pathlib import Path
import re
import struct
from zipfile import ZipFile


def require(condition, label):
    if not condition:
        raise ValueError(label)


def audit(directory, manifest):
    artifacts = manifest["artifacts"]
    require(len({a["name"] for a in artifacts}) == len(artifacts) == 8,
            "incomplete manifest")
    paths = {}
    for item in artifacts:
        name = item["name"]
        require(re.fullmatch(r"p518-[a-z]+", name), "invalid name")
        path = directory / (name + ".zip")
        require(path.stat().st_size == item["bytes"], name + " size")
        digest = hashlib.sha256()
        with path.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                digest.update(chunk)
        require(digest.hexdigest() == item["sha256"], name + " digest")
        with ZipFile(path) as archive:
            require(archive.testzip() is None, name + " zip CRC")
        paths[name] = path

    with ZipFile(paths["p518-contract"]) as proof:
        names = ["Bytes518", "Coherence518", "Ranges518", "Caller518",
                 "Projection518", "readers518"]
        log = "\n".join(proof.read("evidence/" + n + ".log").decode() for n in names)
        reports = re.findall(r"'P518\.(\w+)' depends on axioms: \[([^\]]*)\]", log)
        require(len(set(n for n, _ in reports)) == 27 and "sorryAx" not in log,
                "unexpected theorem count or placeholder")
        for theorem, axioms in reports:
            require(set(axioms.split(", ")) <= {"propext", "Classical.choice", "Quot.sound"},
                    "axioms " + theorem)
        print("23 general declarations and 4 reader witnesses matched the axiom policy")

    with ZipFile(paths["p518-interpreter"]) as miri, ZipFile(
            paths["p518-symbolic"]) as kani:
        require(miri.read("src/moves517.rs") == kani.read("moves517.rs"),
                "interpreter and symbolic source mismatch")
        for model in ("stacked", "tree"):
            for seed in range(3):
                prefix = f"{model}-{seed}"
                require(miri.read(prefix + ".log") == miri.read("Captured513.lean"),
                        "release disagreement " + prefix)
                require(b"PASS 518 sparse moves 256 and owned insertions 12" in
                        miri.read(prefix + ".stderr.log"), "sparse coverage " + prefix)
            control = miri.read(model + "-hole.log")
            require(b"error: Undefined Behavior:" in control and b"memory is uninitialized"
                    in control and b"holes518.rs" in control, model + " hole control")
        require(b"169 successfully verified harnesses, 0 failures" in kani.read("fixed517.log"),
                "fixed harnesses")
        for name in ("dispatch516", "grow", "vacant", "frame", "occupied"):
            require(b"VERIFICATION:- SUCCESSFUL" in kani.read(name + ".log"), name)
        print("Shared move code, six interpreter runs, hole controls and 174 harnesses matched")

    with ZipFile(paths["p518-weak"]) as archive:
        rows = archive.read("all.log").decode().splitlines()
        counts = Counter()
        for a, b in zip(rows[::2], rows[1::2], strict=True):
            tag, raw, mo = a.split(" ", 2)
            require(tag == "READ518" and b == "EXEC517 " + mo, "unpaired record")
            reader = int(raw)
            xs = json.loads(mo)
            state, holder = 3, None
            for t, old, new in xs:
                require(state == old and {reader, t} <= {1, 2}, "coherence")
                if old == 3:
                    require(new == 1, "claim")
                    holder = t
                elif old == 1 and new == 5:
                    require(t == reader != holder, "queue")
                else:
                    require(old in (1, 5) and new == 0 and t == holder != reader,
                            "release")
                state = new
            require(state == 0, "missing completion")
            counts[reader, len(xs)] += 1
        require(set(counts) == {(1, 2), (1, 3), (2, 2), (2, 3)}, "coverage")
        print("Observed execution counts by reader and number of modifications", counts)

    with ZipFile(paths["p518-observed"]) as archive:
        trace = archive.read("trace.log").decode()
        headers = re.findall(r"^RAW516 (\d+) ([0-9a-f]{160})$", trace, re.M)
        wires = re.findall(r"^WIRE516 (\[.*\])$", trace, re.M)
        work = re.findall(r"^TRACE518 work (\d+) (0x[0-9a-f]+)$", trace, re.M)
        retained = re.findall(r"^TRACE518 retained (\d+)$", trace, re.M)
        require(len(headers) == len(wires) == len(work) == len(set(retained)) == 2,
                "native call count")
        for (addr, raw), wire, (serial, pointer), saved in zip(
                headers, wires, work, retained, strict=True):
            entry = json.loads(archive.read("entry." + str(retained.index(saved)) + ".json"))
            require(entry["context_address"] == int(addr) and
                    entry["context_words"] == json.loads(wire), "observer disagreement")
            require(entry["verdict"] == 1 and entry["input_buffers_unchanged"] and
                    entry["callee_saved_preserved"] and entry["direction_flag_preserved"],
                    "ABI or verifier rejection")
            require(entry["linked_library_sha256"] ==
                    archive.read("p4-elf-sha256.txt").decode().split()[0], "library mismatch")
            require(entry["entry_program_sha256"] == entry["expected_program_sha256"] and
                    entry["entry_program_bytes"] == 8171680, "guest disagreement")
            fields = list(struct.unpack("<10Q", bytes.fromhex(raw)))
            require(fields == json.loads(wire), "context encoding")
            require(serial == saved and fields[8] == int(pointer, 16), "scratch generation")
            require((fields[1], fields[3], fields[9]) == (189840, 1021460, 100196),
                    "unexpected fixture lengths")
            ranges = sorted([(int(addr), 80), (fields[0], fields[1]),
                             (fields[2], fields[3]*8), (fields[8], fields[9]*8)])
            for j, (base, size) in enumerate(ranges):
                end = base + size
                require(0 < base and end < 2**64, "wrapped range")
                if j:
                    require(sum(ranges[j-1]) <= base, "overlap")
        require(archive.read("ctx518.bin") == bytes.fromhex(headers[-1][1]),
                "last context")
        require(len(archive.read("proof518.bin")) == 189840, "last proof length")
        print("Two native header encodings, ranges and generation pairs matched")

    with ZipFile(paths["p518-lowering"]) as pair, ZipFile(
            paths["p518-counterfactual"]) as results:
        invoked = Counter(s.split()[0] for s in results.read("pair/invoked.txt").decode().splitlines()
                          if not s.endswith("--version"))
        require(invoked == {"original": 6, "bundled": 6, "corrected": 6}, "invocations")
        with ZipFile(paths["p518-symbolic"]) as kani:
            require(kani.read("moves517.rs") == results.read("moves517.rs"), "matrix source")
        for name in ("original", "corrected"):
            digest = hashlib.sha256(pair.read(name)).hexdigest()
            require(digest + "  pair/" + name in manifest["hashes"], "comparison identity")
            if name == "corrected":
                require(any(line.startswith(digest + "  ") for line in manifest["symbolic"]),
                        "fixed-position backend")
            require(digest + "  " + name in pair.read("hashes.txt").decode().splitlines(),
                    "backend identity " + name)
        require(pair.read("lower.patch") == results.read("pair/lower.patch"),
                "lowering diff mismatch")
        rows = results.read("outcomes.txt").decode().splitlines()
        require(len(rows) == 18 and rows == manifest["matrix"], "matrix")
        for row in rows:
            _, backend, harness, label = row.split()
            log = results.read(f"{backend}-{harness}.log").decode()
            ok = label == "verified"
            require(("VERIFICATION:- SUCCESSFUL" if ok else "VERIFICATION:- FAILED")
                    in log, "unexpected verifier output " + row)
            if not ok:
                require("Failed Checks: assertion failed:" in log, "non-assertion failure")
        print("Both backend hashes, patch identity and 18 verdicts matched")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    parser.add_argument("--manifest", type=Path,
                        default=Path(__file__).with_name("P518-evidence.json"))
    args = parser.parse_args()
    audit(args.directory, json.loads(args.manifest.read_text()))
