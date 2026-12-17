"""Shin Megami Tensei's layout (games/sfc/SFC-56A9AAB6.lua): the message window's two rows boxed where they show,
for as long as their cells stand in video memory; rows written elsewhere, or no video memory, give none. Invented
lines."""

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
SCRIPT = ROOT / "games/sfc/SFC-56A9AAB6.lua"
KA, TA, NA, SPACE, WAIT = 0x2A, 0x34, 0x39, 0xCF, 0xAB
FIRST, SECOND, THIRD = (0x3C00 + row * 32 + 4 for row in (14, 16, 18))
ELSEWHERE = 0x3C00 + 15 * 32 + 8


def cells(*codes):
    return [0x2000 | code for code in codes]


def write(where, row):
    return (struct.pack(f"<HH{len(row)}H", where, len(row), *row)
            + struct.pack(f"<HH{len(row)}H", where - 0x20, len(row), *([0x2000 | SPACE] * len(row))))


def memory(writes, rows=2):
    chunks = {0x7E0100: bytes(2) + writes + bytes(160), 0x7E0A2A: bytes([rows, 0]),
              0x00FFC0: b"DIGITAL DEVIL STORY  " + bytes(7) + bytes.fromhex("8b5274ad")}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def vram(*rows):
    """Video memory with `rows` ((where, cells), …) in the tile map."""
    out = bytearray(0x10000)
    for where, row in rows:
        out[2 * where:2 * where + 2 * len(row)] = struct.pack(f"<{len(row)}H", *row)
    return bytes(out)


def run(moments, video=True, rows=2):
    """`moments`: (writes, video memory) a frame each; the window has `rows` rows."""
    regions = {"vram": moments[0][1]} if video else {}
    with rd.Reader(memory(moments[0][0], rows), platform="sfc", game_id="SFC-56A9AAB6", regions=regions,
                   data={"tbl": b"# made up\n"}) as r:
        r.load(bundle(SCRIPT), "SFC-56A9AAB6.lua")
        events = []
        for frame, (writes, shown) in enumerate(moments, 1):
            r.read = memory(writes, rows)
            if video:
                r.regions["vram"] = shown
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def box(column, top):
    return [32 + 8 * column, top, 8, 13]


ONE = cells(KA, TA, SPACE, NA)
TWO = cells(NA, KA)


def test_the_first_row_is_boxed_where_it_shows():
    said, layouts = run([(write(FIRST, ONE), vram((FIRST, ONE)))] * 4)
    assert [e["text"] for e in said] == ["かた　な"] and said[0]["window"] == "message"
    assert layouts[-1]["glyphs"] == [box(0, 110), box(1, 110), box(2, 110), box(3, 110)]
    assert layouts[-1]["space"] == [256, 224] and layouts[-1]["box"] == [24, 107, 208, 35]


def test_the_second_row_has_the_first_as_earlier():
    both = vram((FIRST, ONE), (SECOND, TWO))
    said, layouts = run([(write(FIRST, ONE), vram((FIRST, ONE)))] * 3 + [(write(SECOND, TWO), both)] * 3)
    assert [e["text"] for e in said] == ["かた　な", "なか"]
    assert layouts[-1]["glyphs"] == [box(0, 124), box(1, 124)]
    if rd.script_level() >= 2:                                             # a runtime that gives `earlier`
        assert [e["glyphs"] for e in layouts[-1]["earlier"]] == [[box(c, 110) for c in range(4)]]


def test_the_boxes_go_when_the_cells_do_and_not_when_the_wait_mark_blinks():
    waiting, blinked = ONE + cells(WAIT), ONE + cells(SPACE)
    moments = ([(write(FIRST, waiting), vram((FIRST, waiting)))] * 3
               + [(write(FIRST, blinked), vram((FIRST, blinked)))] * 3
               + [(b"", vram())] * 2)
    said, layouts = run(moments)
    assert len(said) == 1
    assert [bool(e.get("closed")) for e in layouts] == [False, True]


def test_a_row_written_elsewhere_closes_the_layout():
    letter = cells(KA, SPACE)
    moments = ([(write(FIRST, ONE), vram((FIRST, ONE)))] * 3
               + [(write(ELSEWHERE, letter), vram((FIRST, ONE), (ELSEWHERE, letter)))] * 3)
    said, layouts = run(moments)
    assert [e["text"] for e in said] == ["かた　な", "か"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True]


def test_no_video_memory_no_layout():
    said, layouts = run([(write(FIRST, ONE), vram((FIRST, ONE)))] * 4, video=False)
    assert len(said) == 1 and layouts == []


def test_a_third_row_shows_14_pixels_below_the_second_and_the_box_grows():
    rows = [(FIRST, ONE), (SECOND, TWO), (THIRD, ONE)]
    moments = [(write(where, row), vram(*rows[:k + 1])) for k, (where, row) in enumerate(rows) for _ in range(3)]
    said, layouts = run(moments, rows=3)
    assert len(said) == 3
    assert layouts[-1]["glyphs"] == [box(c, 138) for c in range(4)] and layouts[-1]["box"] == [24, 107, 208, 49]


def test_a_row_past_the_windows_rows_has_no_place():
    moments = ([(write(FIRST, ONE), vram((FIRST, ONE)))] * 3
               + [(write(THIRD, TWO), vram((FIRST, ONE), (THIRD, TWO)))] * 3)
    said, layouts = run(moments, rows=2)
    assert len(said) == 2
    assert [bool(e.get("closed")) for e in layouts] == [False, True]
