"""Ghost Trick's talk box layout (games/nds/BGTJ.lua), from the game's state: the canvas's place and margin, the
rows typed and the pen. Invented text, invented numbers where they don't matter."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

from test_scripts import ROOT, ghost_trick_words

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

KANA = "あいうえおかきくけこさしすせそたちつてとなにぬねの" "はひふへほまみむめもやゆよらりるれろわをん"
TBL = "\n".join(f"{0x40 + i:02X}00={ch}" for i, ch in enumerate(KANA)).encode()
SCENE = 0x02160000
BOX, ROW = 0xFF02, 0xFF01


def memory(script, at, canvas=(24, 0), margin=8, rows=2, pen=(8 + 14 * 2, 20), hidden=False, start=None):
    attr0 = canvas[1] | 0x4000 | (0x0200 if hidden else 0)
    chunks = {SCENE: script, 0x020D9F48: struct.pack("<I", at), 0x023FFE00: b"GHOSTTRICK-JBGTJ",
              0x023CA120: struct.pack("<HHH", attr0, canvas[0] | 0x8000, 0x0400),
              0x0217BBD0: struct.pack("<hhhh", canvas[0], canvas[1], 0, 0) + struct.pack("<h", rows),
              0x0217BBE0: struct.pack("<h", margin), 0x0217BC10: struct.pack("<I", SCENE if start is None else start),
              0x020D9FEC: struct.pack("<hh", *pen)}

    def read(address, size):
        for begin, data in chunks.items():
            if begin <= address < begin + len(data):
                return data[address - begin:address - begin + size]
        return b""
    return read


def run(moments):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="BGTJ", data={"tbl": TBL}) as r:
        r.load(bundle(ROOT / "games/nds/BGTJ.lua"), "BGTJ.lua")
        r.picture(256, 384)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


PAGE = ghost_trick_words(0xFF2D, 1, 0, "あいうえ", ROW, "かきく", BOX)
END = SCENE + len(PAGE) - 2              # typed out, AT stands on the box's end


def test_a_typed_out_box_is_laid_out_from_its_canvas_margin_and_pen():
    texts, lays = run([memory(PAGE, SCENE)] + [memory(PAGE, END)] * 2)
    assert [t["text"] for t in texts] == ["あいうえ\nかきく"]
    (lay,) = lays
    # Rows: the second row's pen y is 20, so the first stands 21 above it; ink from 7 below a cell's y.
    left, top = 24 + 8, 192 + 0 + 20 - 21 + 7
    assert lay["glyphs"] == [[left + 14 * k, top, 14, 16] for k in range(4)] + [None] + \
        [[left + 14 * k, top + 21, 14, 16] for k in range(3)]
    assert lay["box"] == [left, top, 56, 37]


def test_a_box_still_typing_gets_no_layout_until_the_pen_reaches_its_end():
    typing = memory(PAGE, END, rows=1, pen=(8 + 14 * 2, -1))
    texts, lays = run([memory(PAGE, SCENE), typing, typing, memory(PAGE, END)])
    assert len(texts) == 1 and len(lays) == 1


def test_the_box_at_the_bottom_and_a_one_row_page():
    page = ghost_trick_words(0xFF2D, 1, 0, "さしす", BOX)
    end = SCENE + len(page) - 2
    texts, lays = run([memory(page, SCENE), memory(page, end, canvas=(0, 144), margin=13, rows=1, pen=(13 + 28, 10))])
    (lay,) = lays
    assert lay["glyphs"] == [[13 + 14 * k, 192 + 144 + 10 + 7, 14, 16] for k in range(3)]


def test_the_box_hidden_closes_the_layout_and_a_box_showing_another_page_gets_none():
    texts, lays = run([memory(PAGE, SCENE), memory(PAGE, END), memory(PAGE, END, hidden=True)])
    assert [lay.get("glyphs") is None for lay in lays] == [False, True]
    texts, lays = run([memory(PAGE, SCENE), memory(PAGE, END, start=END)])
    assert lays == []
