"""Check cross-event identities in a single, serial aggregate process."""
import json
from pathlib import Path


def validate(events, captures):
    alloc, cold, first, warm, second = events
    assert [row[0] for row in events] == ["alloc", "cache", "use", "cache", "use"]
    _, guest, words, data, length, capacity = alloc
    assert 0 < words <= 2**34 and 5 <= length <= capacity
    assert 0 < guest and guest % 8 == 0 and guest + words * 8 < 2**64
    assert 0 < data and data % 8 == 0 and data + capacity * 8 < 2**64
    assert guest + words * 8 <= data or data + capacity * 8 <= guest
    obj = cold[-1]
    assert obj and cold == ["cache", 0, guest, guest, words, obj]
    assert warm == ["cache", 1, guest, guest, words, obj]
    assert first == second == ["use", obj, data, length]
    assert len(captures) == 2
    for snap in captures:
        assert snap["context_words"][2:4] == [data, length]
        assert snap["verdict"] == 1
    assert captures[0]["entry_program_sha256"] == captures[1]["entry_program_sha256"]


def main():
    events = []
    for line in Path("trace.log").read_text().splitlines():
        if line.startswith("TRACE510 "):
            _, name, *args = line.split()
            events.append([name, *[int(a, 0) for a in args]])
    captures = [json.loads(Path(f"entry.{i}.json").read_text()) for i in range(2)]
    validate(events, captures)
    for row, col in [(0, 3), (1, 2), (2, 1), (3, 1), (4, 3)]:
        altered = [e.copy() for e in events]
        altered[row][col] ^= 8
        try:
            validate(altered, captures)
        except AssertionError:
            continue
        raise RuntimeError("missed record mutation")
    print("PASS cold/warm", events, "five record edits rejected")


if __name__ == "__main__":
    if not __debug__:
        raise RuntimeError("assertions disabled")
    main()
