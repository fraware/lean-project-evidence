"""Local CBMC 6.11.0 experiment. Change only aligned, whole-element updates."""
from pathlib import Path
import sys
p = Path(sys.argv[1])
s = p.read_text()
a = s.index("static exprt lower_byte_update_array_vector_unbounded(")
b = s.index("/// Apply a byte update", a)
body = s[a:b]
old = """      equal_exprt{tail_size, from_integer(0, tail_size.type())},
      last_index,
      plus_exprt{last_index, from_integer(1, last_index.type())}"""
new = """      and_exprt{
        equal_exprt{tail_size, from_integer(0, tail_size.type())},
        notequal_exprt{initial_bytes, subtype_size}},
      last_index,
      plus_exprt{last_index, from_integer(1, last_index.type())}"""
old2 = """        equal_exprt{
          typecast_exprt::conditional_cast(
            array_comprehension_index, last_index.type()),
          last_index},
        std::move(last_update_value),"""
new2 = """        and_exprt{
          notequal_exprt{tail_size, from_integer(0, tail_size.type())},
          equal_exprt{
            typecast_exprt::conditional_cast(
              array_comprehension_index, last_index.type()),
            last_index}},
        std::move(last_update_value),"""
if body.count(old) != 1 or body.count(old2) != 1:
    raise RuntimeError("unexpected lowering implementation")
p.write_text(s[:a]+body.replace(old,new).replace(old2,new2)+s[b:])
