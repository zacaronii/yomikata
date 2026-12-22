"""Moonlight Syndrome's layout (games/ps1/SLPS-01001.lua): each character the window draws is a sprite the game
adds to a ring of 256 at 0x8008F640 (16-byte packets, x and y at +8 and +10), the next slot at 0x80092F20; a
space draws none.
The list isn't emptied between pages, so what a page gains is its last sprites. A box is the step to the next in
its row, 14 after a row's last, 16 high. Invented text."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, moon_data, sparse  # noqa: E402

WAITING = 2
OLD = [(32, 160), (45, 160), (32, 176)]   # what an earlier page left in the list


def cells(text: str) -> bytes:
    back = {}
    for code, ch in tbl.parse((ROOT / "games/ps1/SLPS-01001.kana").read_text(encoding="utf-8")).chars.items():
        back.setdefault(ch, code)
    return b"".join({"\n": b"\xFF\xFD"}.get(ch) or back[ch] for ch in text)


def memory(page: str, spots, state: int = WAITING, up: int = 0x80, ring: bytes | None = None, nxt: int | None = None,
           colour: int = 0x80):
    """The window reading `page` (to its end), with the list of sprites `spots` drawn (or the whole `ring`), the
    last faded in to `colour`."""
    script = b"\x12\x34\x80\x00" + cells(page) + b"\xFF\xFF"
    offset = len(script) - 2
    drawn = b"".join(struct.pack("<IIhhI", 0x03000000, 0x7C808080, x, y, 0) for x, y in spots)
    if spots:
        drawn = drawn[:-12] + bytes([colour]) + drawn[-11:]
    drawn = ring if ring is not None else drawn.ljust(16 * 256, b"\0")
    return sparse({0x80017278: struct.pack("<I", 0x0C005CF9), 0x80021C74: struct.pack("<I", 0x0C009385),
                   0x8002FD3C: struct.pack("<I", 0x0C00BE00), 0x8008BEF0: struct.pack("<III", 0x80150000, offset, 36),
                   0x8008BF00: struct.pack("<i", state), 0x8008F0E4: bytes([up]), 0x8008E33C: bytes([0]),
                   0x8008F640: drawn, 0x80092F20: struct.pack("<I", len(spots) if nxt is None else nxt),
                   0x80150000: script + bytes(64)})


def row(y: int, *xs: int):
    return [(x, y) for x in xs]


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory("", []), platform="ps1", game_id="SLPS-01001", data=moon_data())
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-01001.lua"), "SLPS-01001.lua")
        self.reader.picture(320, 240)
        self.reader.take()

    def show(self, *args, **kwargs):
        self.frame += 1
        self.reader.read = memory(*args, **kwargs)
        self.reader.frame(self.frame)
        self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def test_a_part_gets_the_last_sprites_in_the_list_one_box_each():
    run = Run()
    run.show("きょうは", OLD + row(160, 32, 45, 57, 71))
    assert run.said() == ["きょうは"]
    [layout] = run.layouts()
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == [[32, 160, 13, 16], [45, 160, 12, 16], [57, 160, 14, 16], [71, 160, 14, 16]]
    assert layout["box"] == [32, 160, 53, 16]


def test_what_the_page_gains_on_its_next_row():
    run = Run()
    first = OLD + row(160, 32, 45, 57, 71)
    run.show("きょうは", first)
    run.show("きょうは\nあめ", first + row(176, 32, 46))
    assert run.said() == ["きょうは", "あめ"]
    assert run.layouts()[-1]["glyphs"] == [[32, 176, 14, 16], [46, 176, 14, 16]]


def test_a_line_break_inside_a_part_has_no_box():
    run = Run()
    run.show("きょ\nあめ", OLD + row(160, 32, 45) + row(176, 32, 46))
    assert run.layouts()[-1]["glyphs"] == [[32, 160, 13, 16], [45, 160, 14, 16], None,
                                           [32, 176, 14, 16], [46, 176, 14, 16]]


def test_a_space_draws_no_sprite_and_has_no_box():
    run = Run()
    run.show("あ　め", row(160, 32, 60))
    assert run.layouts()[-1]["glyphs"] == [[32, 160, 14, 16], None, [60, 160, 14, 16]]


def test_sprites_that_dont_make_the_rows_give_no_layout():
    run = Run()
    run.show("きょうは", row(160, 32, 45) + row(176, 32, 46))       # two rows for one
    run.show("あめ", [(32, 160)])                                   # too few
    assert run.said() == ["きょうは", "あめ"]
    assert run.layouts() == []


def test_the_layout_closes_when_the_window_goes_down():
    run = Run()
    run.show("あめ", row(160, 32, 46))
    run.show("あめ", row(160, 32, 46), state=0, up=0)
    assert run.layouts()[-1] is None
    run.show("あめ", row(160, 32, 46))
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None
