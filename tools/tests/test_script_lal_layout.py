"""Live A Live's layout (games/sfc/SFC-A07624CD.lua): each character boxed by the cell of the pen's grid it was drawn
in, laid out when its text is said, if the window's picture has ink in those cells and no other, where the tile
map shows the picture while the window is up. Invented text, table and glyph pictures."""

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
SCRIPT = ROOT / "games/sfc/SFC-A07624CD.lua"
TABLE = "5B=「\n0F=。\n1D00=甲\n1D01=乙\n".encode()
CHECK = bytes.fromhex("110129012f0135013b01500162017701")
START = 0xB000
ACROSS, DOWN, WIDE, LINE = 24, 6, 12, 16


class Game:
    """What the script looks at: where the game is in the script and where its pen is, the window's picture and
    the map that shows it, and words kept in work RAM."""

    def __init__(self, script: bytes, row: int | None = 20):
        self.script, self.row = script, row
        self.at, self.column, self.line, self.shown = START, 0, 0, 3
        self.canvas = bytearray(ACROSS * DOWN * 16)
        self.words: dict[int, bytes] = {}

    def ink(self, column: int, line: int, x: int = 2, y: int = 3, w: int = 7, h: int = 8):
        """An invented glyph: a block of ink in a cell."""
        for py in range(line * LINE + y, line * LINE + y + h):
            for px in range(column * WIDE + x, column * WIDE + x + w):
                o = ((py // 8) * ACROSS + px // 8) * 16 + (py % 8) * 2
                self.canvas[o] |= 0x80 >> (px % 8)
                self.canvas[o + 1] |= 0x80 >> (px % 8)

    def draw(self, size: int, inked: bool = True):
        if inked:
            self.ink(self.column, self.line)
        self.at += size
        self.column += 1

    def memory(self):
        low = bytearray(0x1000)
        low[0x1C1], low[0x1C3] = self.shown, 0xD0
        low[0x1C6:0x1C8] = struct.pack("<H", self.at)
        low[0x1D0], low[0x1D1] = self.column, self.line
        for address, word in self.words.items():
            low[address:address + len(word)] = word
        layer = bytearray(32 * 32 * 2)
        if self.row is not None:
            for r in range(DOWN):
                for c in range(ACROSS):
                    struct.pack_into("<H", layer, 2 * ((self.row + r) * 32 + 4 + c), 0x2100 + r * ACROSS + c)
        chunks = {0x7E0000: bytes(low), 0x7EC000: bytes(layer) + bytes(self.canvas), 0x7F7618: CHECK,
                  0xD0B000: self.script + bytes(64)}

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="sfc", game_id="SFC-A07624CD", data={"tbl": TABLE})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            self.reader.frame(self.frame)
            self.events += [(self.frame, kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for _, kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for _, kind, e in self.events if kind == "layout"]


def boxes(cells, row):
    return [None if c is None else [32 + WIDE * c[0], 8 * row + LINE * c[1], WIDE, LINE] for c in cells]


def two_lines(row=20):
    """「あ甲 い / 乙。: a space inside the first line, the second line's margin, a full stop and a wait."""
    script = bytes([0x5B, 0xB1, 0x1D, 0x00, 0x20, 0xB2, 0x01, 0x20, 0x1D, 0x01, 0x0F, 0x02])
    game = Game(script, row)
    run = Run(game)
    run.tick(2)
    for size, inked in ((1, True), (1, True), (2, True), (1, False), (1, True)):
        game.draw(size, inked)
        run.tick()
    game.at, game.line, game.column = game.at + 2, 1, 1        # a new row and its margin, drawn in one frame
    run.tick()
    game.draw(2)
    run.tick()
    game.draw(1)
    run.tick(8)
    return game, run


def test_a_message_is_boxed_by_the_cells_the_pen_drew_it_in():
    game, run = two_lines()
    assert run.said() == ["「あ甲　い\n乙。"]
    layout = run.layouts()[-1]
    assert layout["space"] == [256, 224]
    assert layout["box"] == [32, 160, 192, 48]
    assert layout["glyphs"] == boxes([(0, 0), (1, 0), (2, 0), (3, 0), (4, 0), None, (1, 1), (2, 1)], 20)
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]


def test_the_window_at_the_top_is_boxed_there():
    game, run = two_lines(row=2)
    assert run.layouts()[-1]["glyphs"][0] == [32, 16, WIDE, LINE]


def test_the_boxes_close_with_the_window_and_come_back_with_its_picture():
    game, run = two_lines()
    game.shown = 0                                               # the window closes, its picture kept
    run.tick(2)
    assert run.layouts()[-1] is None
    game.shown = 3                                               # and opens again on the same picture
    run.tick(2)
    assert run.layouts()[-1]["glyphs"][0] == [32, 160, WIDE, LINE]
    game.row = 2                                                 # moved: closed as it moves, laid out where it stands
    run.tick()
    assert run.layouts()[-1] is None
    run.tick()
    assert run.layouts()[-1]["glyphs"][0] == [32, 16, WIDE, LINE]
    game.canvas[0] ^= 0x01                                       # another picture: closed, and stays closed
    run.tick(3)
    assert run.layouts()[-1] is None


def test_a_word_kept_in_work_ram_is_said_and_boxed_as_drawn():
    # A code the table hasn't got draws 甲乙「 from work RAM: AT points into the word as each character is drawn,
    # and comes back just after the code, the word's last character drawn as it does (or a tick before).
    for last_in_word in (False, True):
        script = bytes([0x10, 0xB1, 0x0F, 0x02])
        game = Game(script)
        game.words[0x300] = bytes([0x1D, 0x00, 0x1D, 0x01, 0x5B, 0x00])
        run = Run(game)
        run.tick(2)
        for end in (0x302, 0x304):
            game.at = end - 1
            game.draw(1)
            run.tick()
        if last_in_word:
            game.at = 0x304
            game.draw(1)
            run.tick()
            game.at = START + 1
        else:
            game.at = START
            game.draw(1)
        run.tick()
        game.draw(1)
        run.tick()
        game.draw(1)
        run.tick(8)
        assert run.said() == ["甲乙「あ。"]
        assert run.layouts()[-1]["glyphs"] == boxes([(c, 0) for c in range(5)], 20)


def test_a_code_from_0x1A_to_0x1C_is_no_kanji():
    game = Game(bytes([0x1A, 0xB1, 0x0F, 0x02]))
    run = Run(game)
    run.tick(2)
    for _ in range(3):
        game.draw(1)
        run.tick()
    run.tick(8)
    assert run.said() == ["�あ。"]


def test_ink_outside_the_cells_or_a_map_without_the_picture_leaves_no_layout():
    script = bytes([0xB1, 0xB2, 0x0F, 0x02])
    for stray, row in ((True, 20), (False, None)):
        game = Game(script, row)
        run = Run(game)
        run.tick(2)
        for _ in range(3):
            game.draw(1)
            run.tick()
        if stray:
            game.ink(10, 2)
        run.tick(8)
        assert run.said() == ["あい。"]
        assert not [e for e in run.layouts() if e]
