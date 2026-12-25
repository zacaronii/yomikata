"""Vagrant Story's layout (games/ps1/SLPS-02377.lua): a bubble's characters are 12 by 11 cells from a pen that starts
at the text corner in its record (x, y at +8), steps 12 a character and 13 down a row, moved by the string's own
codes (0xFA b right, 0xFB b down by b / 8, 0xFB 04 rows in the middle of the record's columns, 0xFB 06 narrow
steps); the picture shows the drawn lines the display's screen y lower. Invented text and table."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT  # noqa: E402

BUBBLES, STRING, SCREEN_Y, NARROW, WIDTHS = 0x800F65D0, 0x80110000, 0x8005E18A, 0x800EC028, 0x800EBF84
TABLE = "3E=あ\n3F=い\n40=う\n41=え\n26=。\n8F=　\nEE04=空\n".encode()
A, I, U, E, DOT, SPACE = 0x3E, 0x3F, 0x40, 0x41, 0x26, 0x8F


def memory(codes, corner=(20, 30), columns=10, size=130, shown=11, done=True, down=8, narrow=b""):
    """Bubble 0 up with `codes` (an 0xE7 is added), its text corner, columns and width as given."""
    record = (struct.pack("<I", STRING) + bytes(4) + struct.pack("<hh", *corner) + bytes(8) + bytes([shown])
              + bytes(3) + bytes([columns]) + bytes(7) + struct.pack("<H", size) + bytes(14))
    chunks = {BUBBLES - 5: bytes([0x42 if done else 0x02, 0, 0, 0, 0]) + record, STRING: bytes(codes) + b"\xe7",
              0x80012000: struct.pack("<I", 0x27BD0018), 0x80018000: struct.pack("<I", 0xA4A0FF8E),
              SCREEN_Y: struct.pack("<h", down), NARROW: narrow.ljust(32, b"\0"),
              WIDTHS + 0x50: bytes([7, 30])}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments, picture=(320, 240)):
    with rd.Reader(moments[0], platform="ps1", game_id="SLPS-02377", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-02377.lua"), "SLPS-02377.lua")
        r.picture(*picture)
        events = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += [(kind, e) for kind, e in r.take() if kind in ("text", "layout")]
    said = [e["text"] for kind, e in events if kind == "text"]
    layouts = [None if e.get("closed") else e for kind, e in events if kind == "layout"]
    return said, layouts


def cell(x, y, w=12):
    return [x, y, w, 11]


def test_rows_go_from_the_corner_moved_by_the_strings_codes():
    # 0xFB 0x30: 6 down; 0xFA 0x18: 24 right, each row
    said, [layout] = run([memory([0xFB, 0x30, 0xFA, 0x18, A, I, 0xE8, 0xFA, 0x18, U, 0xEE, 0x04, DOT])] * 10)
    assert said == ["あい\nう空。"]
    y = 30 + 8 + 6
    assert layout["window"] == "bubble0"
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == [cell(44, y), cell(56, y), None, cell(44, y + 13), cell(56, y + 13), cell(68, y + 13)]
    assert layout["box"] == [44, y, 36, 24]


def test_centred_rows_go_in_by_half_the_columns_left():
    # 0xFB 0x98: 19 down; 0xFB 0x04: each row in the middle of 10 columns
    said, [layout] = run([memory([0xFB, 0x98, 0xFB, 0x04, A, I, 0xE8, U, E, I, U], columns=10)] * 10)
    y = 30 + 8 + 19
    row2 = [cell(20 + 36 + 12 * k, y + 13) for k in range(4)]
    assert layout["glyphs"] == [cell(20 + 48, y), cell(80, y), None] + row2


def test_a_space_is_a_step_with_no_box_and_a_picture_of_its_own_width_moves_the_pen():
    # 0xF7 0x51: a picture 30 wide (no character in the text); 0xFA 0xF4: 12 back
    said, [layout] = run([memory([A, SPACE, I, 0xF7, 0x51, U, 0xFA, 0xF4, E])] * 10)
    assert said == ["あ\u3000いうえ"]
    y = 38
    assert layout["glyphs"] == [cell(20, y), None, cell(44, y), cell(86, y), cell(86, y)]


def test_narrow_steps_draw_marked_characters_further_left():
    marks = bytearray(32)
    marks[I >> 3] |= 1 << (I & 7)
    said, [layout] = run([memory([0xFB, 0x06, A, I, U, 0xFB, 0x05, E], narrow=bytes(marks))] * 10)
    assert layout["glyphs"] == [cell(20, 38, 11), cell(30, 38, 9), cell(40, 38, 11), cell(51, 38)]


def test_a_put_in_name_or_number_or_another_picture_size_has_no_layout():
    for code in (0xFD, 0xFE, 0xFF):
        said, layouts = run([memory([A, code, 1, I])] * 10)
        assert said == ["あい"] and layouts == []
    said, layouts = run([memory([A, I])] * 10, picture=(256, 240))
    assert said == ["あい"] and layouts == []


def test_the_layout_stays_while_the_typed_bit_blinks_and_closes_as_the_bubble_shrinks():
    up = memory([A, I])
    said, layouts = run([up] * 10 + [memory([A, I], done=False)] + [up] * 3)
    assert len(layouts) == 1
    said, layouts = run([up] * 10 + [memory([A, I], size=100)])
    assert len(said) == 1 and layouts[-1] is None
    said, layouts = run([up] * 10 + [memory([A, I], shown=0)])
    assert layouts[-1] is None
