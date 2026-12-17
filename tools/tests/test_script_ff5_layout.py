"""Where Final Fantasy V's script says its page is drawn: the window's row and how far the page is typed, from the
game's work RAM. An invented table and invented lines."""

import os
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
SCRIPT = ROOT / "games/sfc/SFC-9EA60A02.lua"
HEADER = b"FINAL FANTASY 5      "
PAGE, LEADS, WINDOW, ROW, TYPED = 0x19D3, 0x1A13, 0x0BB5, 0x0BB4, 0x0BAB
TABLE = "\n".join(["# invented", "40=そ", "41=ら", "42=に", "43=く", "44=も", "1E10=空"]).encode()


def moment(rows, row=1, typed=None, open_=True):
    """Work RAM with a page of `rows` (lists of codes; ints a byte, (lead, byte) a kanji, None a blank), the
    window at `row`, typed up to `typed` (all of it by default)."""
    ram = bytearray(0x20000)
    cells, leads = bytearray(b"\xFF" * 64), bytearray(64)
    end = 0
    for r, codes in enumerate(rows):
        for c, code in enumerate(codes):
            if isinstance(code, tuple):
                leads[16 * r + c], cells[16 * r + c] = code
            elif code is not None:
                cells[16 * r + c] = code
        cells[16 * r + len(codes)] = 0x01
        end = 16 * r + len(codes) + 1
    cells[end] = 0x17
    ram[PAGE:PAGE + 64], ram[LEADS:LEADS + 64] = cells, leads
    ram[WINDOW] = 5 if open_ else 0
    ram[ROW] = row
    ram[TYPED] = end + 2 if typed is None else typed

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0xC0FFC0 <= address < 0xC0FFC0 + len(HEADER):
            return HEADER[address - 0xC0FFC0:address - 0xC0FFC0 + size]
        return b""
    return read


def run(moments, loaded_at=None):
    with rd.Reader(moments[0], platform="sfc", game_id="SFC-9EA60A02", data={"tbl": TABLE}) as r:
        r.load(bundle(SCRIPT), "SFC-9EA60A02.lua")
        events = []
        for frame, read in enumerate(moments, 1):
            if frame == loaded_at:
                r.state_loaded()
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def box(r, c, row=1):
    return [24 + 13 * c, 16 * row + 9 + 16 * r, 12, 12]


def test_a_page_at_the_top_and_at_the_bottom():
    for row in (1, 8):
        said, (layout,) = run([moment([[0x40, 0x41], [None, None, 0x42, 0x43]], row=row)] * 10)
        assert said == ["そら\nにく"]
        assert layout["space"] == [256, 224] and layout["box"] == [16, 16 * row - 1, 224, 80]
        assert layout["glyphs"] == [box(0, 0, row), box(0, 1, row), None, box(1, 2, row), box(1, 3, row)]


def test_a_kanji_and_a_gap_between_characters():
    said, (layout,) = run([moment([[(1, 0x10), None, 0x44]])] * 10)
    assert said == ["空　も"] and layout["glyphs"] == [box(0, 0), None, box(0, 2)]


def test_only_the_cells_typed_have_boxes_and_more_come_as_it_types():
    rows = [[0x40, 0x41, 0x42, 0x43]]
    said, layouts = run([moment(rows, typed=3)] * 10 + [moment(rows, typed=5)] * 3 + [moment(rows)] * 3)
    assert said == ["そらにく"]
    assert [e["glyphs"] for e in layouts] == [
        [box(0, 0), None, None, None],
        [box(0, 0), box(0, 1), box(0, 2), None],
        [box(0, 0), box(0, 1), box(0, 2), box(0, 3)],
    ]


def test_the_boxes_go_when_the_window_shuts_or_the_next_page_comes():
    shown = moment([[0x40, 0x41]])
    for then in (moment([[0x40, 0x41]], open_=False), moment([[0x42]])):
        said, layouts = run([shown] * 10 + [then] * 3)
        assert [bool(e.get("closed")) for e in layouts][:2] == [False, True]


def test_a_loaded_state_lays_the_page_out_again():
    said, layouts = run([moment([[0x40]])] * 10 + [moment([[0x40]], row=8)] * 10, loaded_at=11)
    assert said == ["そ", "そ"]
    assert [e["glyphs"] for e in layouts if not e.get("closed")] == [[box(0, 0)], [box(0, 0, 8)]]
