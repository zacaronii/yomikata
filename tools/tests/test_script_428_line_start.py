"""428's script (games/psp/ULJS00219.lua): the dots and dashes the game draws by command before a line's first
character are said with the line, and the same bytes in another command's numbers aren't. The lines are written for
the test."""

import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
ROW_ENDS, PAGE_ENDS = b"\x02\x1b\x00", b"\x1f\x00"
DOTS, DASH, WAIT, GAP = b"\x43\x02\x01\x00" * 2 + b"\x0f\x01\x08", b"\x2b\x01\x02", b"\x2d\x04\x00\x00\x00\x1e", b"\x1e\x00"


def line(text):
    return b"\x01" + text.encode("shift_jis") + ROW_ENDS


def said(page):
    script = b"\0" * 0x20 + b"K01A_0010_0010\0" + page + b"\x1e\x00"  # PC stands past a press's wait
    base, holder = 0x08B73000, 0x08912340
    heap = bytearray(0x200000)
    found = struct.pack("<4I", 0, 0x00318280, 0, 1) + struct.pack("<II", 7, base + 0x1000 + len(script))
    heap[holder - 0x08800000:holder - 0x08800000 + len(found)] = found
    struct.pack_into("<I", heap, 0x44000, 0x46010001)
    struct.pack_into("<I", heap, 0x104000, 0x0E21EB91)
    chunks = {0x08800000: bytes(heap), base: b"\0" * 0x1000 + script}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    with rd.Reader(read, platform="psp", game_id="ULJS00219") as r:
        r.load(bundle(ROOT / "games/psp/ULJS00219.lua"), "ULJS00219.lua")
        out = []
        for frame in range(1, 40):
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
        return out


@pytest.mark.parametrize("before, drawn", [
    (GAP + DOTS, "……"),
    (GAP + WAIT + DOTS, "……"),
    (GAP + DOTS + GAP, "……"),                       # a gap, or a wait, between the marks and the text
    (GAP + DOTS + WAIT, "……"),
    (GAP + b"\x43\x02\x01\x00" * 3 + b"\x0f\x01\x08", "………"),
    (GAP + DASH, "――"),
    (GAP + DASH + GAP, "――"),
    (GAP + WAIT, ""),
    (GAP + b"\x44\x04\x00\x43\x01" + WAIT, ""),        # 0x43 and 0x2B as another command's numbers
    (GAP + b"\x8a\x09\x04\x2b" + bytes(7), ""),
])
def test_marks_drawn_before_a_lines_first_character(before, drawn):
    assert said(line("うみ") + before + line("そらだ")) == ["うみ\n" + drawn + "そらだ"]


def test_the_first_line_of_a_page_and_a_row_that_ends_in_dots():
    """The dots a row ends in belong to it, not to the next; a page's first line has its own."""
    ends_in_dots = b"\x01" + "うみ".encode("shift_jis") + b"\x02" + DOTS + ROW_ENDS
    assert said(line("まえ") + PAGE_ENDS + GAP + DOTS + ends_in_dots + line("そら")) == ["……うみ……\nそら"]
