"""Valkyrie Profile's layout (games/ps1/SLPM-86379.lua): cell i of the talk window is drawn by the sprite at
0x80099790 + 28 * i, its place counting from the top of the lines drawn, which the display shows the screen
rectangle's y (0x8007E26E) further down. A character's box is its sprite, as wide as the pen moves on to the next
in its row. Laid out with the page, closed when it goes. Invented cell pictures (read as U+FFFD)."""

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
SCRIPT = ROOT / "games/ps1/SLPM-86379.lua"
GLYPHS = (ROOT / "games/ps1/SLPM-86379.glyphs").read_bytes()
WINDOW, TEXT, CELLS, LIST = 0x100000, 0x110000, 0xAD7A0, 0x99790


class Game:
    def __init__(self):
        self.ram = bytearray(0x200000)
        struct.pack_into("<I", self.ram, 0x1074C, 0x0C008EB4)
        struct.pack_into("<I", self.ram, 0x16534, 0x0C005475)
        struct.pack_into("<h", self.ram, 0x7E26E, 8)

    def page(self, rows, seed=1):
        """rows: each a list of (x, y) sprite places, one a character; the cells get invented pictures."""
        struct.pack_into("<I", self.ram, 0x7ECD8, 0x80000000 + WINDOW)
        struct.pack_into("<I", self.ram, WINDOW + 0x338, len(rows) - 1)
        at, cell = TEXT, 0
        for r, places in enumerate(rows):
            start = at
            for _ in places:
                self.ram[at] = 0x21
                at += 1
            if r == len(rows) - 1:
                self.ram[at] = 0
                at += 1
            else:
                self.ram[at:at + 2] = b"\x80\x80"
                at += 2
            row = WINDOW + 0x360 + 20 * r
            struct.pack_into("<III", self.ram, row, 0x80000000 + start, 0x80000000 + at,
                             ((cell >> 4) << 16) | ((cell % 16) * 16))
            struct.pack_into("<I", self.ram, row + 16, (1 if r else 0) << 24)
            for x, y in places:
                self.cell(cell, seed)
                self.sprite(cell, x, y)
                cell += 1

    def cell(self, i, seed):
        picture = bytearray(112)
        for k in range(112):
            picture[k] = ((i * 7 + k * 3 + seed) % 5 == 0) and 0x11 or 0
        self.ram[CELLS + 112 * i:CELLS + 112 * (i + 1)] = picture

    def sprite(self, i, x, y, u=None):
        at = LIST + 28 * i
        self.ram[at + 7] = 0x64
        struct.pack_into("<hh", self.ram, at + 8, x, y)
        self.ram[at + 12] = (i % 16) * 16 if u is None else u
        struct.pack_into("<hh", self.ram, at + 16, 14, 14)

    def close(self):
        struct.pack_into("<I", self.ram, 0x7ECD8, 0)

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            a = address & 0x1FFFFFFF
            return ram[a:a + size] if a < len(ram) else b""
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SLPM-86379", data={"glyphs": GLYPHS})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events if kind == "layout"]


ROWS = [[(24, 24), (37, 24), (47, 24)], [(24, 38), (31, 38)]]


def test_a_page_is_boxed_from_its_cells_sprites_moved_down_to_the_screen():
    game = Game()
    game.page(ROWS)
    run = Run(game)
    run.tick(8)
    assert run.said() == ["\ufffd" * 3 + "\n" + "\ufffd" * 2]
    (lay,) = run.layouts()
    assert lay["window"] == "dialogue" and lay["space"] == [320, 240]
    assert lay["glyphs"] == [[24, 32, 13, 14], [37, 32, 10, 14], [47, 32, 14, 14], None,
                             [24, 46, 7, 14], [31, 46, 14, 14]]
    assert lay["box"] == [24, 32, 37, 28]


def test_the_screen_rectangle_sets_how_far_down():
    game = Game()
    struct.pack_into("<h", game.ram, 0x7E26E, 0)
    game.page(ROWS)
    run = Run(game)
    run.tick(8)
    assert run.layouts()[0]["glyphs"][0] == [24, 24, 13, 14]


def test_a_sprite_that_isnt_the_cells_leaves_the_page_said_and_not_laid_out():
    game = Game()
    game.page(ROWS)
    game.sprite(1, 37, 24, u=0x50)
    run = Run(game)
    run.tick(8)
    assert len(run.said()) == 1 and run.layouts() == []


def test_the_window_going_closes_the_layout():
    game = Game()
    game.page(ROWS)
    run = Run(game)
    run.tick(8)
    game.close()
    run.tick(1)
    assert run.layouts()[-1] is None and len(run.layouts()) == 2


def test_a_new_page_closes_the_layout_and_gets_its_own():
    game = Game()
    game.page(ROWS)
    run = Run(game)
    run.tick(8)
    game.page([[(160, 24), (173, 24)]], seed=2)
    run.tick(1)
    assert run.layouts()[-1] is None
    run.tick(8)
    assert run.layouts()[-1]["glyphs"] == [[160, 32, 13, 14], [173, 32, 14, 14]]


def test_another_picture_size_gets_the_page_and_no_layout():
    game = Game()
    game.page(ROWS)
    run = Run(game, size=(640, 480))
    run.tick(8)
    assert len(run.said()) == 1 and run.layouts() == []
