"""Gensou Suikoden's layout (games/ps1/SLPS-00097.lua): the message window's top left is the halfwords at +0x00
and +0x02 of its record, in the GPU's coordinates (from the screen's middle, 160, 120); row r's cell c is 12 in
and 12 down from it, 12 wide and 14 high. A character's box is its cell. Laid out with the line, closed when the
rows change or the window closes. Invented text."""

import os
import struct
from pathlib import Path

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

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/ps1/SLPS-00097.lua"
TABLE = (ROOT / "games/ps1/SLPS-00097.tbl").read_bytes()
WINDOW_AT, ROWS_AT, MARK = 0x189A90, 0x190000, 0x1BA436
BACK = {}
for _code, _ch in tbl.parse(TABLE.decode("utf-8")).chars.items():
    BACK.setdefault(_ch, _code)


class Game:
    def __init__(self):
        self.ram = bytearray(0x200000)
        for address, word in ((0x9A000, 0x0B2D0B6F), (0x9C000, 0xF4D3F491), (0x95000, 0x040107FF)):
            struct.pack_into("<I", self.ram, address, word)

    def window(self, rows, x=-136, y=22, mark=24, is_open=1):
        struct.pack_into("<I", self.ram, 0x17DBC0, 0x80000000 + WINDOW_AT)
        struct.pack_into("<hh", self.ram, WINDOW_AT, x, y)
        self.ram[WINDOW_AT + 0x08] = is_open
        struct.pack_into("<I", self.ram, WINDOW_AT + 0x18, 0x80000000 + ROWS_AT)
        block = bytearray(BACK["　"] * 80)
        for i, row in enumerate(rows):
            raw = b"".join(BACK[ch] for ch in row)
            block[40 * i:40 * i + len(raw)] = raw
        self.ram[ROWS_AT:ROWS_AT + 160] = block
        self.ram[MARK] = mark

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            a = address & 0x1FFFFFFF
            return ram[a:a + size] if a < len(ram) else b""
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SLPS-00097", data={"tbl": TABLE})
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


def cell(c, r, x=-136, y=22):
    return [160 + x + 12 + 12 * c, 120 + y + 12 + 14 * r, 12, 14]


def test_a_whole_line_is_boxed_cell_by_cell_from_the_windows_place():
    game = Game()
    game.window(["あい", "　か"])
    run = Run(game)
    run.tick(2)
    assert run.said() == ["あい\n　か"]
    (lay,) = run.layouts()
    assert lay["window"] == "dialogue" and lay["space"] == [320, 240]
    assert lay["glyphs"] == [cell(0, 0), cell(1, 0), None, cell(0, 1), cell(1, 1)]
    assert lay["box"] == [36, 154, 24, 28]


def test_the_window_somewhere_else_moves_the_boxes():
    game = Game()
    game.window(["かん"], x=-100, y=-80)
    run = Run(game)
    run.tick(2)
    assert run.layouts()[0]["glyphs"] == [cell(0, 0, -100, -80), cell(1, 0, -100, -80)]


def test_a_line_still_typing_is_not_laid_out():
    game = Game()
    game.window(["あ"], mark=0)
    run = Run(game)
    run.tick(10)
    assert run.said() == [] and run.layouts() == []


def test_new_rows_close_the_layout_and_the_next_line_gets_its_own():
    game = Game()
    game.window(["あい"])
    run = Run(game)
    run.tick(2)
    game.window(["か"], mark=0)
    run.tick(1)
    assert run.layouts()[-1] is None
    game.window(["かん"])
    run.tick(2)
    assert run.said() == ["あい", "かん"]
    assert run.layouts()[-1]["glyphs"] == [cell(0, 0), cell(1, 0)]


def test_the_window_closing_closes_the_layout():
    game = Game()
    game.window(["あい"])
    run = Run(game)
    run.tick(2)
    game.window(["あい"], is_open=0)
    run.tick(1)
    assert run.layouts()[-1] is None and len(run.layouts()) == 2


def test_another_picture_size_gets_the_line_and_no_layout():
    game = Game()
    game.window(["あい"])
    run = Run(game, size=(640, 480))
    run.tick(2)
    assert run.said() == ["あい"] and run.layouts() == []
