"""Build Kani inputs from exact source slices. No changes to the upstream checkout."""
from pathlib import Path
import re
import sys


def one(pattern, text):
    hit, = re.findall(pattern, text, re.M | re.S)
    return hit


def generate(src, dest):
    source = src.read_text()
    constants = "\n".join(one(rf"^(?:pub )?const {key}: [^;\n]+;", source)
                          for key in ["BLOCK_LOG", "PACKED", "TAG_LOW", "TAG_LAST"])
    iv = one(r"^fn iv_word\(.*?^\}", source)
    prepare = one(r"^pub fn prepare\(.*?^\}", source)
    expr = one(r"\.map\(\|four\| (four\.iter\(\).*?)\)\);", prepare)
    pred = one(r"\.filter\((\|&\(_, &word\)\| [^)]+)\)", prepare)
    args = one(r"keccak256_words\(([^|]+), \|k\|", prepare)
    iterator = one(r"for \(position, &word\) in (block\.iter\(\)\.enumerate\(\)\.filter\([^\n]+\)) \{", prepare)
    sort = one(r"members\.sort_by_key\([^\n]+;", prepare)
    dest.mkdir(exist_ok=True)
    here = Path(__file__).parent
    original = (here / "whole.rs.in").read_text()
    prior = original[original.index("    if a == 0"):original.index("    kani::cover!")]
    stage = (here / "stages510.rs.in").read_text()
    stage = stage.replace("@PRIOR@", prior).replace("@ITER@", iterator)
    stage = stage.replace("@SORT@", sort).replace("@FOLD@", expr)
    (dest / "stages.rs").write_text(stage)
    (dest / "rows510.rs").write_bytes((here / "rows510.rs").read_bytes())
    if stage.count("g.keys[1] < g.keys[0]") != 1:
        raise ValueError("ordering anchor")
    (dest / "bad_order.rs").write_text(stage.replace("g.keys[1] < g.keys[0]", "g.keys[1] > g.keys[0]"))
    spec = Path(__file__).with_name("symbolic.rs.in").read_text()
    checks = spec.replace("@FOLD@", expr).replace("@PRED@", pred).replace("@ARGS@", args)
    checks = checks.replace("@ITER@", iterator).replace("@SORT@", sort)
    (dest / "scalar.rs").write_text(constants + "\n" + iv + "\n" + checks)
    (dest / "altered.rs").write_text((dest / "scalar.rs").read_text().replace("w << 16", "w << 15"))
    (dest / "whole.rs").write_text(constants + "\n" + iv + "\n" + prepare + "\n" +
                                  Path(__file__).with_name("whole.rs.in").read_text())


if __name__ == "__main__":
    generate(Path(sys.argv[1]), Path(sys.argv[2]))
