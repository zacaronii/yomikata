"""Memories Off's layout (games/ps1/SLPS-02296.lua): the routine at 0x80029F5C draws row r's character c at
x 16 + 19c, y 160 + 17r; a box is the pen's cell, 19 by 17. A space has no box; nothing is laid out while a page
types, when a choice is up, or for a page with a one-byte character. Invented text."""

import os

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, mo_memory, sparse  # noqa: E402

CHOICE_ROWS = 0x80074E4A


def cells(rows):
    """The glyphs of `rows` (a wide space has none), a line break between."""
    out = []
    for r, row in enumerate(rows):
        if r:
            out.append(None)
        out += [None if ch == "　" else [16 + 19 * c, 160 + 17 * r, 19, 17] for c, ch in enumerate(row)]
    return out


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(mo_memory(shown=0), platform="ps1", game_id="SLPS-02296")
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-02296.lua"), "SLPS-02296.lua")
        self.reader.picture(512, 240)
        self.reader.take()

    def show(self, read):
        self.frame += 1
        self.reader.read = read
        self.reader.frame(self.frame)
        self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def with_choice(read, rows):
    extra = sparse({CHOICE_ROWS: bytes([rows])})
    return lambda address, size: extra(address, size) or read(address, size)


def test_a_page_is_laid_out_on_the_grid_once_typed():
    run = Run()
    run.show(mo_memory(["あいうえお", "かき　く　　"], [5, 6], typed=24))
    assert run.layouts() == []
    run.show(mo_memory(["あいうえお", "かき　く　　"], [5, 6]))
    [layout] = run.layouts()
    assert layout["space"] == [512, 240]
    assert layout["glyphs"] == cells(["あいうえお", "かき　く"])   # the padding at the row's end is dropped
    assert layout["box"] == [16, 160, 95, 34]


def test_typing_the_next_page_or_closing_takes_the_boxes_away():
    run = Run()
    run.show(mo_memory(["あいう"], [3]))
    run.show(mo_memory(["えお"], [2], typed=1))
    run.show(mo_memory(["えお"], [2]))
    run.show(mo_memory(["えお"], [2], shown=0))
    layouts = run.layouts()
    assert [lay and lay["glyphs"] for lay in layouts] == [cells(["あいう"]), None, cells(["えお"]), None]


def test_a_choice_or_a_one_byte_character_is_not_laid_out():
    run = Run()
    run.show(with_choice(mo_memory(["どれ？"], [3]), 1))
    run.show(mo_memory(["あA"], [2]))
    assert [e["text"] for kind, e in run.events if kind == "text"] == ["どれ？", "あA"]
    assert run.layouts() == []
