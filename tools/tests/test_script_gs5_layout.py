"""Gyakuten Saiban 5's layout (games/3ds/CTR-P-AGKJ.lua, lib/gyakuten3ds.lua): a page said once it has typed out
is drawn on a fixed grid from the window's first cell, its rows where the scene's markup breaks them (found by the
page's <E800> number). A page the markup doesn't give exactly, one too wide or with too many rows, has no
layout. Invented text."""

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

HEAP, MARKUP_AT = 0x12A00000, 0x1B300000


def memory(text: str = "", shown: int = 0, number: int = 0, markup: str = ""):
    """The window showing `shown` characters of `text`, its page's number `number`, and the scene's markup."""
    return sparse({0x1AF79D3C: text.encode("utf-32-le") + bytes(8), 0x1AF79C24: struct.pack("<I", shown),
                   0x1AF79C2C: struct.pack("<I", number), 0x1AF79BFC: struct.pack("<I", MARKUP_AT - HEAP),
                   MARKUP_AT: markup.encode("utf-8") + bytes(16), 0x1B7ECE20: b"GS5_jpn"})


SCENE = ("<E800 7>ほかの<E101 2>ページ\r\nです<PAGE>"
         "<E800 8><E300 1>あいう　えお\r\nかきく<E402>け<PAGE>"
         "<E800 9>さしすせそ<PAGE>")


def cells(rows):
    """The glyphs of rows of characters on the grid, a space's as None (the script's false)."""
    return [None if ch == "　" else [48 + 17 * c, 188 + 27 * r, 17, 18]
            for r, row in enumerate(rows) for c, ch in enumerate(row)]


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(), platform="3ds", game_id="CTR-P-AGKJ")
        self.reader.load(bundle(ROOT / "games/3ds/CTR-P-AGKJ.lua"), "CTR-P-AGKJ.lua")
        self.reader.take()

    def show(self, frames: int, *args, **kwargs):
        self.reader.read = memory(*args, **kwargs)
        for _ in range(frames):
            self.frame += 1
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def typed(run: Run, text: str, number: int, markup: str = SCENE, stand: int = 100):
    for n in range(1, len(text) + 1):
        run.show(1, text, n, number, markup)
    run.show(stand, text, len(text), number, markup)


def test_a_page_is_cells_on_the_grid_in_its_markups_rows_a_space_without_a_box():
    run = Run()
    typed(run, "あいう　えおかきくけ", 8)
    assert run.said() == ["あいう　えおかきくけ"]
    [layout] = run.layouts()
    assert layout["space"] == [400, 480]
    assert layout["glyphs"] == cells(["あいう　えお", "かきくけ"])
    assert layout["box"] == [48, 188, 17 * 6, 27 + 18]


def test_the_layout_goes_when_the_page_does():
    run = Run()
    typed(run, "あいう　えおかきくけ", 8)
    run.show(1, "", 0, 8)
    assert run.layouts()[-1] is None
    typed(run, "さしすせそ", 9)
    assert run.layouts()[-1]["glyphs"] == cells(["さしすせそ"])


def test_a_page_the_markup_doesnt_give_too_wide_a_row_or_too_many_rows_has_no_layout():
    run = Run()
    typed(run, "たちつてと", 9)                  # the number's page is another
    typed(run, "なにぬねの", 5)                  # no such number
    wide = "は" * 19
    typed(run, wide, 3, markup="<E800 3>" + wide + "<PAGE>")
    typed(run, "まみむ", 4, markup="<E800 4>ま\r\nみ\r\nむ<PAGE>")
    assert run.said() == ["たちつてと", "なにぬねの", wide, "まみむ"]
    assert run.layouts() == []


def test_the_layout_closes_on_a_loaded_state():
    run = Run()
    typed(run, "さしすせそ", 9)
    assert run.layouts()[-1] is not None
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None


def test_a_row_the_markup_centres_has_its_middle_at_the_centre_its_half_width_rounded_up_to_the_left():
    run = Run()
    typed(run, "あいうかき", 5, markup="<E800 5><E042><CNTR>あいう\r\n<E042><CNTR>かき<PAGE>")
    assert run.layouts()[-1]["glyphs"] == [[175 + 17 * c, 188, 17, 18] for c in range(3)] + \
        [[184 + 17 * c, 215, 17, 18] for c in range(2)]
