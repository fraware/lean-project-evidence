"""Copy the pinned, generic page movement operations verbatim."""
from pathlib import Path
import sys

source = Path(sys.argv[1]).read_text()
print("use std::{mem::MaybeUninit, ptr};")
for signature in ("unsafe fn slice_insert<T>(", "fn move_to_slice<T>("):
    if source.count(signature) != 1:
        raise ValueError(signature)
    i = source.index(signature)
    print(source[i:source.index("\n}", i)+2])
