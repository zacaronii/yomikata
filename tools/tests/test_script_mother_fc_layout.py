"""Mother's layout (games/fc/FC-20CC079D.lua): each character boxed by its cell in the message window, found in the
nametables, at its place less the game's scroll; the console's 240 lines or the 224 a host may cut them to, by the
picture's size; closed when the window or the scroll moves, laid out again where it stands, and when the same
window comes back. Invented text and table."""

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
SCRIPT = ROOT / "games/fc/FC-20CC079D.lua"
TABLE = "00=　\n01=あ\n02=い\n03=か\n".encode()
TAIL = b"MOTHER-1.00     'H\xbd\xa2\x03\x00\x01\x0f\x01\x8d\x92\xf8@\xff{\xfe"
CART, PROGRAM = 0x01000000, 0x40000


class Game:
    """The two nametables side by side (64 by 30), the game's copies of the scroll and of PPUCTRL in work RAM,
    and the cartridge's last bytes."""

    def __init__(self):
        self.tables = [bytearray(0x400), bytearray(0x400)]
        self.sx, self.sy, self.control = 0xE8, 0, 0x88

    def put(self, row: int, col: int, code: int):
        col %= 64
        self.tables[col // 32][row * 32 + col % 32] = code

    def window(self, top: int = 18, left: int = 38, bottom: int = 23):
        self.put(top, left, 0x80)
        for k in range(1, 21):
            self.put(top, left + k, 0x81)
            self.put(bottom, left + k, 0x81)
        self.put(top, left + 21, 0x82)
        for row in range(top + 1, bottom):
            self.put(row, left, 0xBE)
            self.put(row, left + 21, 0xBF)
        self.put(bottom, left, 0x83)

    def close(self, top: int = 18, left: int = 38, bottom: int = 23):
        for row in range(top, bottom + 1):
            for k in range(22):
                self.put(row, left + k, 0)

    def memory(self):
        low = bytearray(0x800)
        low[0xFD], low[0xFC], low[0xFF] = self.sx, self.sy, self.control
        chunks = {0x0000: bytes(low), 0x80002000: bytes(self.tables[0]) + bytes(self.tables[1]),
                  CART + PROGRAM - 32: TAIL}

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(256, 240)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="fc", game_id="FC-20CC079D", data={"tbl": TABLE})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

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


def a_page(game: Game, top: int = 18, left: int = 38):
    """あい か / あ: the dakuten over か."""
    game.window(top, left, top + 5)
    for k, code in enumerate((1, 2, 0, 3)):
        game.put(top + 2, left + 2 + k, code)
    game.put(top + 1, left + 5, 0xFE)
    game.put(top + 4, left + 2, 1)


def cells(x0, y0, columns):
    """Boxes for cells (column inside the window, row below its top), the window's top left at x0, y0."""
    return [None if c is None else [x0 + 8 * c[0], y0 + 8 * (c[1] - 1), 8, 16] for c in columns]


PAGE = [(2, 2), (3, 2), (4, 2), (5, 2), None, (2, 4)]


def test_a_page_is_boxed_at_its_cells_less_the_scroll():
    game = Game()
    run = Run(game)
    a_page(game)
    run.tick(22)
    assert run.said() == ["あい　が\nあ"]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    # the window's top left: column 38 of the two tables, less 0xE8 across; row 18, nothing down
    assert layout["space"] == [256, 240]
    assert layout["box"] == [72, 144, 176, 48]
    assert layout["glyphs"] == cells(72, 144, PAGE)


def test_a_picture_cut_to_224_lines_is_8_higher_and_another_size_gets_none():
    game = Game()
    run = Run(game, size=(256, 224))
    a_page(game)
    run.tick(22)
    layout = run.layouts()[-1]
    assert layout["space"] == [256, 224]
    assert layout["glyphs"] == cells(72, 136, PAGE)

    game = Game()
    run = Run(game, size=(256, 239))
    a_page(game)
    run.tick(22)
    assert run.said() == ["あい　が\nあ"] and run.layouts() == []


def test_the_right_table_and_the_screen_s_wrap_are_followed():
    game = Game()
    game.sx, game.control = 0x10, 0x89           # the screen begins in the right table: 256 + 16 across
    run = Run(game)
    a_page(game, top=2, left=34)
    run.tick(22)
    assert run.layouts()[-1]["box"] == [8 * 34 - 272, 16, 176, 48]


def test_the_boxes_close_while_the_screen_scrolls_and_come_back_where_it_stands():
    game = Game()
    run = Run(game)
    a_page(game)
    run.tick(22)
    game.sx = 0xE0                               # scrolled: closed this frame, laid out where it stands the next
    run.tick()
    assert run.layouts()[-1] is None
    run.tick()
    assert run.layouts()[-1]["glyphs"] == cells(80, 144, PAGE)
    game.sy = 0x10
    run.tick()
    assert run.layouts()[-1] is None
    run.tick()
    assert run.layouts()[-1]["glyphs"] == cells(80, 128, PAGE)


def test_the_same_window_coming_back_is_laid_out_again_without_being_said_again():
    game = Game()
    run = Run(game)
    a_page(game)
    run.tick(22)
    game.close()
    run.tick(3)
    assert run.layouts()[-1] is None
    a_page(game)
    run.tick(22)
    assert run.said() == ["あい　が\nあ"]
    assert run.layouts()[-1]["glyphs"] == cells(72, 144, PAGE)
    game.put(20, 40, 2)                          # another page in it: closed until it is said
    run.tick(5)
    assert run.layouts()[-1] is None


def test_a_window_off_the_picture_gets_no_layout():
    game = Game()
    game.sx = 0x30                               # the window from 304 - 48 = 256 across: past the right edge
    run = Run(game)
    a_page(game)
    run.tick(22)
    assert run.said() == ["あい　が\nあ"] and run.layouts() == []
