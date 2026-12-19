#!/usr/bin/env python3
"""Exercise the real lean-pq C-ABI decode path with a well-framed invalid proof.

The input contains the full deferred-claim prefix for the pinned actual guest
and zero execution-proof bytes. The aggregator MUST reject it, but should
still call its linked execution verifier. GDB independently checks that call.
"""

import ctypes
from pathlib import Path
import sys


def main() -> None:
    if len(sys.argv) != 4:
        raise SystemExit("usage: invalid_decode.py LIBRARY METADATA_FILE RESULT_FILE")
    library, metadata, outfile = sys.argv[1:]
    fields = dict(line.split("=", 1) for line in Path(metadata).read_text().splitlines())
    vars_count = int(fields["bytecode_variables"])
    assert int(fields["raw_words"]) == 1 << vars_count
    data = bytes((vars_count + 1) * 24)
    lib = ctypes.CDLL(library)
    proc = lib.lpq_aggregate_from_bytes
    proc.argtypes = [
        ctypes.c_char_p, ctypes.c_size_t, ctypes.c_void_p,
        ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t,
        ctypes.POINTER(ctypes.c_void_p),
    ]
    proc.restype = ctypes.c_int
    handle = ctypes.c_void_p()
    status = proc(data, len(data), None, 0, None, 0, ctypes.byref(handle))
    if status == 0 or handle.value is not None:
        raise RuntimeError(f"invalid zero-execution-proof was accepted, status={status}")
    Path(outfile).write_text(f"status={status}\nexecution_proof_bytes=0\n")
    print(f"PASS: actual C binding rejected framed invalid aggregate, status={status}")


if __name__ == "__main__":
    main()
