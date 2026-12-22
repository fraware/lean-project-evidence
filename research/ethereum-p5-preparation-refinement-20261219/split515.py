"""Copy split constants and function from the workflow-pinned alloc source."""
from pathlib import Path
import re
import sys

source = Path(sys.argv[1]).read_text()
for name in ["B", "CAPACITY", "KV_IDX_CENTER", "EDGE_IDX_LEFT_OF_CENTER",
             "EDGE_IDX_RIGHT_OF_CENTER"]:
    (item,) = re.findall(rf"^(?:pub\(super\) )?(const {name}: usize = .*;)$", source, re.M)
    print(item)
for item in ("enum LeftOrRight", "fn splitpoint"):
    start = source.index(item)
    print(source[start:source.index("\n}", start) + 2])
