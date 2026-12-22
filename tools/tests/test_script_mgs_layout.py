"""Metal Gear Solid's layout (games/ps1/SLPM-86111.lua): a caption's or radio line's characters boxed where the
proportional pen walk puts them, only when the walk's width is the one the game drew and the sprite is where that
width puts it. Invented lines, records and widths."""

import struct

from test_scripts import ROOT, mgs_codes, mgs_memory  # noqa: E402
from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

DATA = {"tbl": (ROOT / "tables/ps1/SLPM-86111.tbl").read_bytes(), "glyphs": b"# none\n"}
FIXED = {v: struct.unpack(">H", k)[0] for k, v in
         tbl.parse((ROOT / "tables/ps1/SLPM-86111.tbl").read_text(encoding="utf-8")).chars.items()}
TEXT, RADIO_TEXT, TABLE, RADIO_RECORD = 0x800B8E78, 0x80182500, 0x80120000, 0x80186A70


def window(width, rows=2, gap=6, limit=252):
    """A window record: +1 the most rows, +2 spacing, +3 gap, +6 flags, +7 the width drawn, +0x1A the limit."""
    record = bytearray(0x30)
    record[0], record[1], record[3], record[7] = 0x15, rows, gap, width
    record[0x1A:0x1C] = struct.pack("<h", limit)
    return bytes(record)


def packet(x, y, w, h):
    return struct.pack("<I2hI2h", 0x64808080, x, y, 0, w, h)


def memory(text, width, radio=False, up=True, drawn=None, rect=None):
    """The line `text` shown, its window saying `width` (`drawn` if given), the sprite where that width puts it."""
    codes = mgs_codes(text, {}, FIXED)
    drawn = width if drawn is None else drawn
    x = (320 - width) // 2
    rect = rect or ((x, 132, 252, 76) if radio else (x, 195, 256, 19))
    widths = b"".join(struct.pack("<I", (6 if 0 <= k - 0x20 < 0x60 else 0) << 24) for k in range(0xE0))
    extra = {0x800ABFB8: struct.pack("<I", TABLE), TABLE - 0x80: widths, 0x800B0EF2: struct.pack("<h", 8),
             0x800B9D2C: packet(*rect), 0x800BBD2C: packet(*rect)}
    if radio:
        extra.update({RADIO_TEXT: codes, 0x800ADC08: struct.pack("<I", RADIO_RECORD),
                      RADIO_RECORD: window(drawn, rows=4)})
        return mgs_memory(radio=RADIO_TEXT, up=1, lists=extra)
    extra.update({TEXT: codes, 0x800BE444: window(drawn),
                  0x800BE438: bytes([1 if up else 0, 0, 0, 0]) + struct.pack("<4h", *rect)})
    return mgs_memory(line=TEXT, lists=extra)


def run(moments):
    """Text and layout events for each moment (a memory) in turn."""
    out = []
    with rd.Reader(mgs_memory(), platform="ps1", game_id="SLPM-86111", data=DATA) as r:
        r.load(bundle(ROOT / "games/ps1/SLPM-86111.lua"), "SLPM-86111.lua")
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events = r.take()
            out.append(([e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]))
    return out


def test_a_caption_is_boxed_where_the_pen_walk_puts_it():
    out = run([memory("あい A", 36), memory("あい A", 36)])
    assert out[0][0] == ["あい A"]
    layout = out[0][1][-1]
    assert layout["window"] == "caption" and layout["space"] == [320, 240] and layout["box"] == [142, 203, 256, 19]
    assert layout["glyphs"] == [[142, 209, 12, 12], [154, 209, 12, 12], None, [172, 209, 6, 12]]  # no box for a space
    assert out[1] == ([], [])                                           # not again while nothing changes


def test_no_layout_while_the_width_drawn_is_another_and_one_once_it_agrees():
    out = run([memory("あいう", 36, drawn=40), memory("あいう", 36)])
    assert out[0] == (["あいう"], [])
    assert out[1][1][-1]["glyphs"] == [[142 + 12 * k, 209, 12, 12] for k in range(3)]


def test_no_layout_with_the_caption_down_or_the_sprite_elsewhere():
    assert run([memory("あいう", 36, up=False)]) == [(["あいう"], [])]
    assert run([memory("あいう", 36, rect=(100, 195, 256, 19))]) == [(["あいう"], [])]
    out = run([memory("あいう", 36), memory("あいう", 36, up=False)])
    assert out[1][1] and out[1][1][-1].get("closed")


def test_a_radio_line_is_boxed_row_by_row_with_its_reading_left_out():
    out = run([memory("あ#{いう、えお}#|か", 36, radio=True)])
    layout = out[0][1][-1]
    assert out[0][0] == ["あいう\nか"] and layout["window"] == "radio"
    assert layout["box"] == [142, 140, 252, 76]
    assert layout["glyphs"] == [[142, 146, 12, 12], [154, 146, 12, 12], [166, 146, 12, 12], None,
                                [142, 164, 12, 12]]


def test_lines_the_walk_does_not_know_get_no_layout():
    assert run([memory("あい#ー", 42)]) == [(["あい――"], [])]          # the long dash
