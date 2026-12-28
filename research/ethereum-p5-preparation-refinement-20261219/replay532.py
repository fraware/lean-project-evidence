"""Replay the archived platform and allocator translations. Python 3.11+."""
from contextlib import chdir
from pathlib import Path
import json
import subprocess
import sys
import tempfile

import frame532
import platform532


def demand(valid, what):
    if not valid:
        raise ValueError(what)


def main(native, multi):
    here = Path(__file__).resolve().parent
    with chdir(native):
        derived = platform532.layout("observed529.so")
        demand(json.loads(json.dumps(derived)) == json.loads(Path("layout532.json").read_text()),
               "layout no longer matches checker or ELF")
    certificate = frame532.generate(native) + "\n"
    demand(certificate == (here / "Frame532.lean").read_text(), "frame reduction changed")
    logs = [multi / "release.log"] + [multi / f"{m}-{seed}.log"
        for m in ("stacked","tree") for seed in (1,11,37)]
    raw = subprocess.check_output([sys.executable, here / "cert532.py", *logs])
    demand(raw == (multi / "Trials532.lean").read_bytes(), "allocation reduction changed")
    print("PASS 532 two native and seven allocation reductions")

    # Read-only links for large binaries. Edit only new JSON in the temporary directory.
    name = "platform532.0.json"
    cases = [
        (("areas","stack",0),0,"area binding"),
        (("gotBytes","memcpy"),"00"*8,"GOT"),
        (("targets","memset"),0,"GOT"),
        (("retBytes",),"00"*8,"return slot"),
        (("sections",".rodata"),"00"*32,".rodata"),
        (("sections",".text"),"00"*32,".text"),
        (("words",2),0,"header"),
        (("pid",),0,"cross-call identity"),
    ]
    with tempfile.TemporaryDirectory() as tmp:
        dest = Path(tmp)
        for f in native.iterdir():
            if f.name != name:
                (dest / f.name).symlink_to(f)
        for fields, value, reason in cases:
            obj = json.loads((native / name).read_text())
            cursor = obj
            for key in fields[:-1]:
                cursor = cursor[key]
            cursor[fields[-1]] = value
            (dest / name).write_text(json.dumps(obj))
            try:
                frame532.generate(dest)
            except ValueError as exc:
                demand(str(exc) == reason, f"unexpected reason {exc}")
            else:
                raise RuntimeError(f"mutation survived {fields}")
            print("REJECT", fields, reason)


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit("usage: replay532.py NATIVE_DIR MULTI_DIR")
    main(*(Path(p).resolve() for p in sys.argv[1:]))
