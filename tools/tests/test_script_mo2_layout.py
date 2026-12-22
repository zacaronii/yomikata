"""Memories Off 2nd's layout (games/ps1/SLPS-03292.lua): the window's record (0x11240 after the pointer at
0x80091130) holds its corner at +0x14; a row's characters are 26 apart from it, rows 14 apart, each in a box of
26 by 14, laid out once the record says its text is drawn (+4 is 1). A space has none; nothing is laid out for a
character drawn with an effect (a cell's byte +5 above 1) or a one-byte character. Invented text."""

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

from test_scripts import ROOT, mo2_memory, sparse  # noqa: E402

POINTER, BASE = 0x80091130, 0x800F9A10
WINDOW = BASE + 0x11240
SHAKE = 0x800BFF51
SETTLE = 7  # frames a drawn page stands before its boxes (the picture trails memory by about 5)


def memory(rows=(), name="", drawn=1, corner=(34, 180), shake=(0, 0), effect=1, **kwargs):
    """The game showing `rows` in a window at `corner`, its cells plain (or all with `effect`)."""
    record = bytearray(0x26 + 4 * 22 * 6)
    record[4], record[5] = drawn, 0
    record[0x14:0x18] = struct.pack("<hh", *corner)
    for r in range(4):
        for c in range(22):
            record[0x26 + (r * 22 + c) * 6 + 5] = effect
    extra = sparse({POINTER: struct.pack("<I", BASE), WINDOW: bytes(record), SHAKE: struct.pack("<bb", *shake),
                    BASE + 0x1144: b"\0"})
    rest = mo2_memory(rows, name, **kwargs)
    return lambda address, size: extra(address, size) or rest(address, size)


def cells(rows, x=34, y=180):
    out = []
    for r, row in enumerate(rows):
        if r:
            out.append(None)
        out += [None if ch == "　" else [x + 26 * c, y + 14 * r, 26, 14] for c, ch in enumerate(row)]
    return out


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(), platform="ps1", game_id="SLPS-03292")
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-03292.lua"), "SLPS-03292.lua")
        self.reader.picture(640, 240)
        self.reader.take()

    def show(self, read, frames=1):
        for _ in range(frames):
            self.frame += 1
            self.reader.read = read
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def layouts(self):
        return [(None if e.get("closed") else e["glyphs"]) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def test_a_page_is_laid_out_from_the_windows_corner_once_its_text_is_drawn():
    run = Run()
    run.show(memory(["「あいう", "えお」"], "なまえ", drawn=2))
    assert run.layouts() == []
    run.show(memory(["「あいう", "えお」"], "なまえ"), frames=SETTLE)
    assert run.layouts() == [cells(["「あいう", "えお」"])]
    [layout] = [e for kind, e in run.events if kind == "layout"]
    assert layout["space"] == [640, 240]
    assert layout["box"] == [34, 180, 104, 28]


def test_the_shake_moves_it_and_a_space_has_no_box():
    run = Run()
    run.show(memory(["あ　い"], corner=(20, 100), shake=(-2, 3)), frames=SETTLE)
    assert run.layouts() == [cells(["あ　い"], x=16, y=103)]


def test_a_new_page_or_a_closed_window_takes_the_boxes_away():
    run = Run()
    run.show(memory(["あいう"]), frames=SETTLE)
    run.show(memory(["えお"], drawn=2))
    run.show(memory(["えお"]), frames=SETTLE)
    run.show(memory([]))
    # The new page takes the old one's place in the window: the boxes wait for its text to be drawn.
    assert run.layouts() == [cells(["あいう"]), cells(["えお"]), None]


def test_an_effect_or_a_one_byte_character_is_not_laid_out():
    run = Run()
    run.show(memory(["あいう"], effect=3), frames=SETTLE)
    run.show(memory(["あA"]), frames=SETTLE)
    assert [e["text"] for kind, e in run.events if kind == "text"] == ["あいう", "あA"]
    assert run.layouts() == []
