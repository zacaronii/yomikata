"""Gyakuten Saiban 4's layout (games/nds/AGCJ.lua): the window's text is drawn into a canvas of sprites whose entries
the game keeps a copy of in main memory (the word at AT + 0x1C says where), and beside AT the pen's row, the cells it
has gone on that row and its x (14 a cell). A page standing on its wait is laid out from the canvas's first sprite,
14 across and 18 down, only if its last row and cells are where the pen stands. Invented text."""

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
SCRIPT = bundle(ROOT / "games/nds/AGCJ.lua")
TABLE = (ROOT / "games/nds/AGCJ.tbl").read_bytes()
AT, SECTION, CANVAS = 0x020EC12C, 0x020EC130, 0x020F3CF0
START = 0x02150000
A, I, U, KA, NA, MARU, BLANK = 0xD0, 0xD1, 0xD2, 0xD5, 0xE4, 0x186, 0x18F
WAIT, ROW = 0x02, 0x01


def memory(words, pen, canvas=(9, 148), shown=True):
    """words: the section's script, ending on the page's wait (AT stands on it); pen: (row, cells)."""
    section = b"".join(struct.pack("<H", w) for w in words)
    at = START + len(section) - 2
    row, cells = pen
    x, y = canvas
    chunks = {
        0x023FFE00: b"GYAKUTEN4 JPAGCJ",
        AT: struct.pack("<II", at, START) + bytes(12) + struct.pack("<HHHHI", cells, 0, 14 * cells, row, CANVAS),
        CANVAS: struct.pack("<HHH", (0x4000 | y) if shown else 0x0200, 0x8000 | x, 976),
        START: section + bytes(16),
    }

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(words, pen, frames=6, picture=(256, 384), **kw):
    with rd.Reader(memory(words, pen, **kw), platform="nds", game_id="AGCJ", data={"tbl": TABLE}) as r:
        r.load(SCRIPT, "AGCJ.lua")
        r.picture(*picture)
        for f in range(1, frames + 1):
            r.frame(f)
        events = r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


# A page after the last one's wait: あい / 　かな。  (a row of two, then a blank and three)
PAGE = [U, U, WAIT, A, I, ROW, BLANK, KA, NA, MARU, WAIT]


def test_a_standing_page_is_laid_out_from_the_canvas_cell_by_cell():
    texts, lays = run(PAGE, pen=(1, 4))
    assert [t["text"] for t in texts] == ["あい\n　かな。"]
    assert texts[0]["window"] == "message"
    (lay,) = lays
    assert lay["glyphs"] == [[10, 151, 14, 14], [24, 151, 14, 14], None,
                             None, [24, 169, 14, 14], [38, 169, 14, 14], [52, 169, 14, 14]]
    assert lay["box"] == [10, 151, 56, 32]
    assert lay["space"] == [256, 384]


def test_the_corner_is_the_canvas_s_first_sprite():
    _, lays = run(PAGE, pen=(1, 4), canvas=(20, 100))
    assert lays[0]["glyphs"][0] == [21, 103, 14, 14]


def test_no_layout_when_the_pen_is_elsewhere_or_the_canvas_is_hidden():
    assert run(PAGE, pen=(1, 3))[1] == []            # a cell short: still typing, or not this page
    assert run(PAGE, pen=(0, 4))[1] == []            # on the first row
    assert run(PAGE, pen=(1, 4), shown=False)[1] == []
    assert run(PAGE, pen=(1, 4), picture=(256, 192))[1] == []


def test_a_row_before_the_first_character_and_0x06_s_second_word_leave_the_pen_on_its_row():
    words = [U, U, WAIT, ROW, A, I, 0x06, 0x34, ROW, KA, NA, WAIT]
    texts, lays = run(words, pen=(0, 4))
    assert [t["text"] for t in texts] == ["あいかな"]
    assert lays[0]["glyphs"] == [[10, 151, 14, 14], [24, 151, 14, 14], [38, 151, 14, 14], [52, 151, 14, 14]]


def test_closed_when_the_script_moves_on():
    with rd.Reader(memory(PAGE, (1, 4)), platform="nds", game_id="AGCJ", data={"tbl": TABLE}) as r:
        r.load(SCRIPT, "AGCJ.lua")
        r.picture(256, 384)
        for f in range(1, 7):
            r.frame(f)
        assert [e["glyphs"] is not None for e in r.take("layout")] == [True]
        r.read = memory(PAGE + [A, I], (0, 0))
        r.frame(7)
        closing = r.take("layout")
    assert len(closing) == 1 and not closing[0].get("glyphs")
