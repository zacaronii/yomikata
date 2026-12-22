"""Doubutsu no Mori e+'s layout (games/gc/GAEJ01.lua): mMsg_draw_font's rows from the bubble's centre in mMsg_window
less 96 across and 32 down, a character 12 across and a row 16 down (the game's units), shown on the core's 640 by
528 picture at 2.104 x - 13.7, 2.282 y - 7.2. A page is laid out only while the bubble is drawn whole with no choice
over it, and only when nothing in its message moves the pen otherwise. Invented text."""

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

from test_scripts import ROOT, sparse  # noqa: E402

WINDOW, DATA = 0x812C3998, 0x812C4500
TABLE = b"00=\xe3\x81\x82\n01=\xe3\x81\x84\n02=\xe3\x81\x86\n20=\xe3\x80\x80\n"   # made up: あ, い, う and a blank
PAGE_END = b"\x80\x05\x05\x00\x00"     # a tag of kind 5: the page waits for the button
CENTRE = (160.0, 185.4)


def memory(text: bytes, first: int = 0, last: int | None = None, drawn: int = 1, scale: float = 1.0,
           choosing: int = 0, centre=CENTRE) -> callable:
    """The bubble holding message `text`, its page from byte `first` typed to byte `last` (default: up to the
    first tag of kind 5, or the end)."""
    if last is None:
        end = text.find(PAGE_END)
        last = (end if end >= 0 else len(text)) - 1
    window = bytearray(0xB60)
    window[0:4] = (1).to_bytes(4, "big")
    window[0x0C:0x10] = DATA.to_bytes(4, "big")
    window[0x10:0x18] = struct.pack(">ff", *centre)
    window[0xAA0:0xAA4] = choosing.to_bytes(4, "big")
    window[0xAC2:0xAC4] = last.to_bytes(2, "big")
    window[0xAF2:0xAF4] = first.to_bytes(2, "big")
    window[0xAFC:0xB00] = struct.pack(">f", scale)
    window[0xB0C:0xB10] = drawn.to_bytes(4, "big")
    data = bytearray(0x760)
    data[0:12] = (1).to_bytes(4, "big") + (7).to_bytes(4, "big") + len(text).to_bytes(4, "big")
    data[0x20:0x20 + len(text)] = text
    return sparse({0x80000000: b"GAEJ01\x00\x01", WINDOW: bytes(window), DATA: bytes(data)})


def cell(column: int, row: int, centre=CENTRE) -> list:
    """The cell of the character `column` across and `row` down from the page's first, on the picture."""
    x, y = centre[0] - 96 + 12 * column, struct.unpack(">f", struct.pack(">f", centre[1]))[0] - 32 + 16 * row
    left, top = round(2.104 * x - 13.7), round(2.282 * y - 7.2)
    return [left, top, round(2.104 * (x + 12) - 13.7) - left, round(2.282 * (y + 16) - 7.2) - top]


class Run:
    def __init__(self, picture=(640, 528)):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(b"\x00"), platform="gc", game_id="GAEJ01", data={"tbl": TABLE})
        self.reader.load(bundle(ROOT / "games/gc/GAEJ01.lua"), "GAEJ01.lua")
        self.reader.picture(*picture)

    def show(self, read, frames: int = 30) -> list:
        self.reader.read = read
        out = []
        for _ in range(frames):
            self.frame += 1
            self.reader.frame(self.frame)
            out += self.reader.take()
        self.events += out
        return out


def layouts(events):
    return [e for kind, e in events if kind == "layout"]


def texts(events):
    return [e["text"] for kind, e in events if kind == "text"]


def test_a_page_is_laid_out_on_the_grid_from_the_bubbles_centre():
    run = Run()
    text = b"\x00\x20\x01\xcd\x02\x00\x02" + PAGE_END    # あ　い / うあう
    out = run.show(memory(text))
    assert texts(out) == ["あ\u3000い\nうあう"]
    [where] = layouts(out)
    assert where["space"] == [640, 528]
    assert where["glyphs"] == [cell(0, 0), None, cell(2, 0), None, cell(0, 1), cell(1, 1), cell(2, 1)]
    assert cell(0, 0) == [121, 343, 25, 36]     # where the kept snaps' first characters stand
    right, bottom = cell(2, 1)[0] + cell(2, 1)[2], cell(2, 1)[1] + cell(2, 1)[3]
    assert where["box"] == [121, 343, right - 121, bottom - 343]


def test_rows_before_the_first_said_and_a_moved_bubble_keep_their_places():
    run = Run()
    centre = (170.0, 175.0)
    text = b"\xcd\x01\x01" + PAGE_END    # an empty first row, then いい
    [where] = layouts(run.show(memory(text, centre=centre)))
    assert where["glyphs"] == [cell(0, 1, centre), cell(1, 1, centre)]


def test_a_reading_takes_a_cell_for_each_of_its_characters_in_the_words_place():
    run = Run()
    text = b"\x00" + b"\x80\x06\x01\x00\x05\x0d" + b"\x80\x08\xff\x00\x02\x01\x01\x02" + b"\x54" + b"\x00" + PAGE_END
    out = run.show(memory(text))
    assert texts(out) == ["あいうあ"]
    assert layouts(out)[0]["glyphs"] == [cell(0, 0), cell(1, 0), cell(2, 0), cell(3, 0)]


def test_a_name_put_in_is_laid_out_without_its_colour():
    run = Run()
    text = b"\x7f\x50\x4b\x5f\x9b\x01" + b"\x01\x02" + PAGE_END
    out = run.show(memory(text))
    assert texts(out) == ["いう"]
    assert layouts(out)[0]["glyphs"] == [cell(0, 0), cell(1, 0)]


@pytest.mark.parametrize("mover", [
    b"\x80\x07\x01\x00\x09\x00\x88",        # a line's offset
    b"\x80\x06\x05\x00\x09\x00",            # a line centred
    b"\x80\x07\x01\x00\x0a\x00\x02",        # pixel spacing
    b"\x80\x07\xff\x00\x01\x00\x50",        # a character's scale
    b"\x7f\x54\x00\x00",                    # a control other than a name's colour
])
def test_a_page_whose_message_moves_the_pen_otherwise_is_said_without_a_layout(mover):
    run = Run()
    out = run.show(memory(b"\x00" + mover + b"\x01" + PAGE_END))
    assert len(texts(out)) == 1 and layouts(out) == []


def test_a_scale_set_on_an_earlier_page_keeps_this_one_unlaid():
    run = Run()
    text = b"\x80\x07\xff\x00\x01\x00\x50" + b"\x00" + PAGE_END + b"\x01\x02"
    second = text.index(PAGE_END) + len(PAGE_END)
    out = run.show(memory(text, first=second, last=len(text) - 1))
    assert texts(out) == ["いう"] and layouts(out) == []


def test_the_layout_closes_under_a_choice_when_the_bubble_hides_and_when_the_page_gives_way():
    text = b"\x00\x01" + PAGE_END + b"\x02\x02"
    second = text.index(PAGE_END) + len(PAGE_END)
    for change in (dict(choosing=1), dict(drawn=0), dict(scale=0.5)):
        run = Run()
        assert len(layouts(run.show(memory(text)))) == 1
        out = run.show(memory(text, **change), 5)
        assert [e.get("closed") for e in layouts(out)] == [True]
        assert layouts(run.show(memory(text), 30)) == []        # the same page again: not said or laid out again
    run = Run()
    run.show(memory(text))
    out = run.show(memory(text, first=second, last=second))     # the next page, typing
    assert [e.get("closed") for e in layouts(out)] == [True] and texts(out) == []
    out = run.show(memory(text, first=second, last=len(text) - 1))
    assert texts(out) == ["うう"] and layouts(out)[0]["glyphs"] == [cell(0, 0), cell(1, 0)]


def test_no_layout_while_the_bubble_opens_or_on_another_picture():
    text = b"\x00\x01" + PAGE_END
    run = Run()
    out = run.show(memory(text, scale=0.6))
    assert texts(out) == ["あい"] and layouts(out) == []
    run = Run(picture=(640, 480))
    out = run.show(memory(text))
    assert texts(out) == ["あい"] and layouts(out) == []
