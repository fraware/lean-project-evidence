"""Transplant just CBMC's multi-element symbolic update fix to 6.11.0."""
from pathlib import Path
import sys

dst, upstream = map(Path, sys.argv[1:])
s, u = dst.read_text(), upstream.read_text()

def section(text):
    i = text.index("static exprt lower_byte_update_array_vector_unbounded(")
    j = text.index("/// Apply a byte update",i)
    return text[i:j]

s = s.replace(section(s), section(u))
start = s.index("    return lower_byte_update_array_vector_unbounded(")
end = s.index("      ns);",start)
call = s[start:end]
for line in ["      subtype,\n","      initial_bytes,\n"]:
    if call.count(line) != 1:
        raise ValueError("unexpected call arguments")
    call = call.replace(line,"")
dst.write_text(s[:start]+call+s[end:])
