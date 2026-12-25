"""Gensou Suikoden II's layout (games/ps1/SLPM-86168.lua): the dialogue window's rows start at the halfwords at +0x54
and +0x56 of its record, cells the bytes at +0x11 wide and +0x12 high; the GPU draws them offset by the screen's
middle (160, 120). A character's box is its cell. Laid out with the line or the answers, closed when the rows
change, the window goes, or the window takes a press (its +0x01 closing count reaching 11, or the waiting bits
clearing with the rows still up). Invented text."""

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
SCRIPT = ROOT / "games/ps1/SLPM-86168.lua"
TABLE = (ROOT / "tables/ps1/SLPM-86168.tbl").read_bytes()
WINDOW_AT, ROWS_AT, NAME_AT = 0x1B000, 0x1C000, 0x1D000
CODES = {"　": 0x0010, "あ": 0x0046, "い": 0x0047, "か": 0x004B, "ん": 0x006D}


class Game:
    def __init__(self):
        self.ram = bytearray(0x200000)
        for address, word in ((0x8007F764, 0x0C023835), (0x8008FE00, 0x0C024047), (0x800BBE5C, 0x0C01D278)):
            struct.pack_into("<I", self.ram, address & 0x1FFFFF, word)

    def window(self, rows, x=-138, y=48, state=1, choosing=0, cursor=0):
        w = WINDOW_AT
        struct.pack_into("<I", self.ram, 0x2590C, 0x80000000 + w)
        struct.pack_into("<I", self.ram, w + 0x64, 0x80000000 + ROWS_AT)
        struct.pack_into("<I", self.ram, w + 0x80, 0x80000000 + NAME_AT)
        struct.pack_into("<hh", self.ram, w + 0x54, x, y)
        self.ram[w + 0x11], self.ram[w + 0x12] = 12, 14
        self.ram[w + 0x21], self.ram[w + 0x0C], self.ram[w + 0x9F] = state, choosing, cursor
        cells = bytearray(46 * 4)
        for r, row in enumerate(list(rows) + [""] * (4 - len(rows))):
            for c in range(23):
                ch = row[c] if c < len(row) else "　"
                struct.pack_into("<H", cells, r * 46 + 2 * c, CODES[ch])
        self.ram[ROWS_AT:ROWS_AT + len(cells)] = cells
        self.ram[NAME_AT:NAME_AT + 4] = struct.pack("<HH", CODES["か"], 0)

    def close(self):
        struct.pack_into("<I", self.ram, 0x2590C, 0)

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            a = address & 0x1FFFFFFF
            return ram[a:a + size] if a < len(ram) else b""
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SLPM-86168", data={"tbl": TABLE})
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


def cell(c, r):
    return [22 + 12 * c, 168 + 14 * r, 12, 14]


def test_a_waiting_line_is_boxed_cell_by_cell_from_the_window_record():
    game = Game()
    game.window(["あい", "　か"])
    run = Run(game)
    run.tick(2)
    assert run.said() == ["あい\n　か"]
    (lay,) = run.layouts()
    assert lay["window"] == "dialogue" and lay["space"] == [320, 240]
    assert lay["glyphs"] == [cell(0, 0), cell(1, 0), None, cell(0, 1), cell(1, 1)]
    assert lay["box"] == [22, 168, 24, 28]


def test_the_window_somewhere_else_moves_the_boxes():
    game = Game()
    game.window(["かん"], x=-100, y=-80)
    run = Run(game)
    run.tick(2)
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[60, 40, 12, 14], [72, 40, 12, 14]]


def test_a_line_still_typing_is_neither_said_nor_laid_out_until_it_waits_or_stands():
    game = Game()
    game.window(["あ"], state=0)
    run = Run(game)
    run.tick(10)
    assert run.said() == [] and run.layouts() == []
    game.window(["あい"], state=0)
    run.tick(31)
    assert run.said() == ["あい"] and len(run.layouts()) == 1


def test_new_rows_close_the_layout_and_the_next_line_gets_its_own():
    game = Game()
    game.window(["あい"])
    run = Run(game)
    run.tick(2)
    game.window(["か"], state=0)
    run.tick(1)
    assert run.layouts()[-1] is None
    game.window(["かん"])
    run.tick(2)
    assert run.said() == ["あい", "かん"]
    assert run.layouts()[-1]["glyphs"] == [cell(0, 0), cell(1, 0)]
    game.close()
    run.tick(1)
    assert run.layouts()[-1] is None


def test_answers_are_boxed_too():
    game = Game()
    game.window(["あい", "かん"], state=0, choosing=1)
    run = Run(game)
    run.tick(2)
    texts = [e for kind, e in run.events if kind == "text"]
    assert texts[0]["channel"] == "choice" and texts[0]["text"] == "あい\nかん"
    up = [[x, y - 1, w, h] for x, y, w, h in (cell(0, 0), cell(1, 0))]    # the answer under the cursor
    assert run.layouts()[0]["glyphs"] == up + [None, cell(0, 1), cell(1, 1)]


def test_another_picture_size_gets_the_line_and_no_layout():
    game = Game()
    game.window(["あい"])
    run = Run(game, size=(640, 480))
    run.tick(2)
    assert run.said() == ["あい"] and run.layouts() == []


def test_the_window_closing_after_a_press_closes_the_layout_when_the_text_leaves():
    game = Game()
    game.window(["あい"])
    run = Run(game)
    run.tick(2)
    for count in (13, 12):
        game.ram[WINDOW_AT + 0x01] = count
        run.tick(1)
    assert len(run.layouts()) == 1 and run.layouts()[0] is not None
    game.ram[WINDOW_AT + 0x01] = 11
    run.tick(1)
    assert run.layouts()[-1] is None
    game.ram[WINDOW_AT + 0x01] = 0
    run.tick(5)
    assert run.layouts()[-1] is None and len(run.layouts()) == 2
    assert run.said() == ["あい"]


def test_a_press_inside_a_speech_closes_the_layout_while_the_rows_stay():
    game = Game()
    game.window(["あい"])
    run = Run(game)
    run.tick(2)
    game.ram[WINDOW_AT + 0x21] = 0
    run.tick(40)
    assert run.layouts()[-1] is None and len(run.layouts()) == 2
    game.window(["かん"])
    run.tick(2)
    assert run.said() == ["あい", "かん"]
    assert run.layouts()[-1]["glyphs"] == [cell(0, 0), cell(1, 0)]
