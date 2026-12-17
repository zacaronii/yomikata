"""Dragon Quest III's layout (games/gbc/CGB-BD3J.lua): the message window is a band the game sets apart line by line
(its top, its text's scroll and its height in work RAM), showing the map at 0x9C00's text rows; each character is
boxed by its 8 by 16 cell less its last row where the band shows the line whole, when the tiles' ink agrees with
the page said; closed when the band moves, scrolls or changes. Invented text and table."""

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
SCRIPT = ROOT / "games/gbc/CGB-BD3J.lua"
HEADER = b"GBDQ3\0\0\0\0\0\0BD3J\xc0"
TABLE = "# made up\n9A=。\n".encode()
END, WAIT, ROW, SPACE = 0xF7, 0xFA, 0xF1, 0xDB
A, I, KA, N = 0x24, 0x25, 0x29, 0x51          # あ い か ん by the order of the kana
INK, BLANK = 0x01, 0x00                        # tiles (from 0x9000): one all ink, one blank


class Game:
    """The cartridge with two pages in bank 2, the pointer into it, the band's bytes, and video memory with the
    text's rows in the map at 0x9C00."""

    def __init__(self, top: int = 0, scroll: int = 0, tall: bool = True):
        self.cart = bytearray(0xC000)
        first = bytes([END, A, I, SPACE, KA, ROW, N, WAIT])        # あい　か / ん
        second = bytes([I, A, END])                                # いあ
        self.cart[0x8100:0x8100 + len(first)] = first
        self.cart[0x8100 + len(first):0x8100 + len(first) + len(second)] = second
        self.ends = [0x4100 + len(first), 0x4100 + len(first) + len(second)]
        self.at = 0x4100
        self.top, self.scroll, self.tall = top, scroll, tall
        self.vram = bytearray(0x4000)
        self.vram[0x1000 + INK * 16:0x1000 + INK * 16 + 16] = b"\xff" * 16

    def line(self, row, marks):
        """The text's line on map rows `row` and `row` + 1: an inked character for each 1."""
        for col in range(18):
            inked = col < len(marks) and marks[col] == "1"
            for half in (0, 1):
                self.vram[0x1C00 + 32 * ((row + half) % 32) + 1 + col] = INK if inked else BLANK

    def memory(self):
        chunks = {0x0134: HEADER, 0xC205: bytes([8 if self.tall else 0, 2]) + self.at.to_bytes(2, "little"),
                  0xC216: bytes([self.scroll, self.top]), 0xC219: bytes([0]), 0xCDBA: bytes([0]),
                  0x01000000: bytes(self.cart)}

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(160, 144), video: bool = True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        self.reader = rd.Reader(game.memory(), platform="gbc", game_id="CGB-BD3J", data={"tbl": TABLE},
                                regions=self.regions)
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            if self.video:
                self.regions["vram"] = bytes(self.game.vram)
            self.reader.frame(self.frame)
            self.events += [(self.frame, kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for _, kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for _, kind, e in self.events if kind == "layout"]


FIRST = "あい　か\nん"


def first_page(game: Game, run: Run, rows=(20, 22)):
    game.line(rows[0], "1101")
    if rows[1] is not None:
        game.line(rows[1], "1")
    game.at = game.ends[0]
    run.tick(6)


def box(x, y):
    return [x, y, 8, 15]


def first_glyphs(y1, y2):
    return [box(8 * c, y1) for c in range(1, 5)] + [None, box(8, y2)]


def test_a_page_is_boxed_by_its_cells_in_the_band():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    assert run.said() == [FIRST]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    assert layout["space"] == [160, 144]
    assert layout["box"] == [0, 0, 160, 45]
    assert layout["glyphs"] == first_glyphs(7, 23)


def test_the_band_lower_down_the_screen():
    game = Game(top=99)
    run = Run(game)
    run.tick()
    first_page(game, run)
    layout = run.layouts()[-1]
    assert layout["box"] == [0, 99, 160, 45]
    assert layout["glyphs"] == first_glyphs(106, 122)


def test_the_text_scrolled_up_a_line():
    game = Game(scroll=16)
    run = Run(game)
    run.tick()
    first_page(game, run, rows=(22, 24))
    assert run.layouts()[-1]["glyphs"] == first_glyphs(7, 23)


def test_a_short_band_shows_one_line():
    game = Game(tall=False)
    run = Run(game)
    run.tick()
    game.line(20, "1")                            # the page's last row, ん, on the only line shown
    game.line(22, "1101")
    game.at = game.ends[0]
    run.tick(6)
    layout = run.layouts()[-1]
    assert layout["box"] == [0, 0, 160, 37]
    assert layout["glyphs"] == [None] * 4 + [None, box(8, 7)]


def test_while_the_text_scrolls_there_is_no_layout():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    for scroll in range(2, 16, 2):
        game.scroll = scroll
        run.tick()
        assert run.layouts()[-1] is None


def test_a_picture_of_another_size_or_no_window_gets_no_layout():
    game = Game()
    run = Run(game, size=(256, 224))
    run.tick()
    first_page(game, run)
    assert run.said() == [FIRST]
    assert run.layouts() == []
    game = Game(top=0xFF)
    run = Run(game)
    run.tick()
    first_page(game, run)
    assert run.said() == [FIRST]
    assert run.layouts() == []


def test_the_layout_closes_when_the_window_changes_and_comes_back_when_it_shows_the_page_again():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    assert run.layouts()[-1] is not None
    game.line(22, "")                             # the second line cleared under the page
    run.tick(2)
    assert run.layouts()[-1] is None
    game.line(22, "1")                            # the same page shown again
    run.tick(2)
    assert run.layouts()[-1]["glyphs"] == first_glyphs(7, 23)
    assert run.said() == [FIRST]


def test_the_row_before_a_page_still_showing_is_earlier():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    game.line(20, "1")                            # ん moved up; いあ typed on the second line
    game.line(22, "11")
    game.at = game.ends[1]
    run.tick(6)
    assert run.said() == [FIRST, "いあ"]
    layout = run.layouts()[-1]
    assert layout["glyphs"] == [box(8, 23), box(16, 23)]
    if rd.script_level() >= 2:                    # a runtime that gives `earlier`
        assert [e["glyphs"] for e in layout["earlier"]] == [[None] * 4 + [None, box(8, 7)]]


def test_without_video_memory_there_is_no_layout():
    game = Game()
    run = Run(game, video=False)
    run.tick()
    first_page(game, run)
    assert run.said() == [FIRST]
    assert run.layouts() == []
