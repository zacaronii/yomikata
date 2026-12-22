"""Gakkou de Atta Kowai Hanashi S's layout (games/ps1/SLPS-00404.lua): the page is drawn in columns from the right.
The first is at x 289, each next 30 to its left, after a line break or a wrap the game marks; a column's characters
step 15 down from y 17, each in a 15-wide, 15-high cell. A choice's answers get no layout. Invented text."""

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

from test_scripts import ROOT, gakkou_memory  # noqa: E402


def cell(column: int, row: int) -> list:
    return [289 - 30 * column, 17 + 15 * row, 15, 15]


def column(at: int, count: int, first: int = 0) -> list:
    return [cell(at, row) for row in range(first, first + count)]


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(gakkou_memory(), platform="ps1", game_id="SLPS-00404")
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-00404.lua"), "SLPS-00404.lua")
        self.reader.picture(320, 240)
        self.reader.take()

    def show(self, frames: int = 1, **kwargs):
        read = gakkou_memory(**kwargs)
        for _ in range(frames):
            self.frame += 1
            self.reader.read = read
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [(e["channel"], e["text"]) for kind, e in self.events if kind == "text"]

    def layouts(self, window="dialogue"):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == window]


def test_a_waiting_page_has_a_cell_for_each_character_down_its_columns():
    run = Run()
    run.show(typed="あいう^えお", waiting=3)
    assert run.said() == [("dialogue", "あいうえお")]
    [layout] = run.layouts()
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == column(0, 3) + column(1, 2)
    assert layout["box"] == [259, 17, 45, 45]


def test_a_line_break_starts_the_next_column_and_has_no_cell():
    run = Run()
    run.show(typed="あい\nうえお", waiting=3)
    [layout] = run.layouts()
    assert layout["glyphs"] == column(0, 2) + [None] + column(1, 3)


def test_what_a_page_gains_gets_only_its_own_cells():
    run = Run()
    run.show(typed="あい\nうえ", count=2, waiting=2)
    run.show(typed="あい\nうえ", waiting=3)
    first, second = run.layouts()
    assert first["glyphs"] == column(0, 2)
    assert second["glyphs"] == column(1, 2)
    assert second["box"] == [259, 17, 15, 30]


def test_a_new_page_starts_again_at_the_right():
    run = Run()
    run.show(typed="あい^う|えお", waiting=3)
    assert run.said() == [("dialogue", "えお")]
    assert run.layouts()[-1]["glyphs"] == column(0, 2)


def test_an_ending_sign_hangs_below_a_full_column():
    run = Run()
    run.show(typed="あ" * 13 + "。^い", waiting=3)
    assert run.layouts()[-1]["glyphs"] == column(0, 14) + [cell(1, 0)]


def test_the_layout_closes_when_the_window_empties_and_a_choice_has_none():
    run = Run()
    run.show(typed="行く？", waiting=3)
    run.show()
    run.show(question="行く？", answers=("行く", "行かない"), listed=2, ready=1)
    assert run.said() == [("dialogue", "行く？"), ("choice", "行く\n行かない")]
    assert run.layouts()[-1] is None
    assert len(run.layouts()) == 2
    assert run.layouts("choice") == []


def test_a_loaded_state_closes_the_layout():
    run = Run()
    run.show(typed="あい", waiting=3)
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None
