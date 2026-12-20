"""Gyakuten Kenji 2's layout (games/nds/BXOJ.lua): the windows draw on a background layer, and the game keeps one pen
for them in main memory (x at 0x020D99CE, y at 0x020D99D0, in dots from the text's corner). A character moves it 14
on, a row's end back to 0 and 20 down, U+E050's value to that x. A page standing is laid out only if it ends where
the pen is. Invented text."""

import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = (ROOT / "games/nds/BXOJ.lua").read_text(encoding="utf-8")
FIRST, APART, PEN = 0x020D928C, 0x31C, 0x020D99CE


def page(*codes):
    return b"".join(struct.pack("<H", c) for c in codes) + b"\0\0"


def memory(pages, pen):
    """pages: window number (0-2) to its page's bytes; pen: (x, y)."""
    chunks = {0x023FFE00: b"GYAKUKEN2\0\0\0BXOJ", PEN: struct.pack("<HH", *pen)}
    for k, raw in pages.items():
        chunks[FIRST + k * APART] = raw + bytes(0x200)

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(pages, pen, frames=47, picture=(256, 384)):
    with rd.Reader(memory(pages, pen), platform="nds", game_id="BXOJ") as r:
        r.load(SCRIPT, "BXOJ.lua")
        r.picture(*picture)
        for f in range(1, frames + 1):
            r.frame(f)
        events = r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


# かな / 　いか。  (a row of two, then a blank and three)
TWO_ROWS = page(0x304B, 0x306A, 0x000A, 0xFF3F, 0x3044, 0x304B, 0x3002)


def test_page_ending_at_the_pen_is_laid_out_cell_by_cell():
    texts, lays = run({1: TWO_ROWS}, pen=(4 * 14, 20))
    assert [t["window"] for t in texts] == ["message"]
    (lay,) = lays
    assert lay["window"] == "message"
    assert lay["glyphs"] == [[9, 150, 14, 14], [23, 150, 14, 14], None,
                             None, [23, 170, 14, 14], [37, 170, 14, 14], [51, 170, 14, 14]]
    assert lay["box"] == [9, 150, 56, 34]
    assert lay["space"] == [256, 384]


def test_no_layout_when_the_pen_is_elsewhere():
    texts, lays = run({1: TWO_ROWS}, pen=(3 * 14, 20))      # the pen one character short: not this page, or typing
    assert len(texts) == 1
    assert lays == []
    _, lays = run({1: TWO_ROWS}, pen=(4 * 14, 0))           # on the first row
    assert lays == []


def test_a_valued_mark_sets_the_pen_and_other_marks_take_no_room():
    raw = page(0xE050, 22, 0xE043, 0xFF11, 0xFF12, 0x000A, 0xE050, 36, 0x3042, 0xE040)
    texts, lays = run({0: raw}, pen=(36 + 14, 20))
    assert texts[0]["text"] == "１２\nあ"
    assert lays[0]["glyphs"] == [[31, 150, 14, 14], [45, 150, 14, 14], None, [45, 170, 14, 14]]


def test_closed_when_the_page_changes():
    with rd.Reader(memory({1: TWO_ROWS}, (56, 20)), platform="nds", game_id="BXOJ") as r:
        r.load(SCRIPT, "BXOJ.lua")
        r.picture(256, 384)
        for f in range(1, 48):
            r.frame(f)
        assert [e["glyphs"] is not None for e in r.take("layout")] == [True]
        r.read = memory({1: page(0x3042)}, (14, 0))
        r.frame(48)
        closing = r.take("layout")
    assert len(closing) == 1 and not closing[0].get("glyphs")


def test_no_layout_on_another_picture_size():
    _, lays = run({1: TWO_ROWS}, pen=(56, 20), picture=(256, 192))
    assert lays == []
