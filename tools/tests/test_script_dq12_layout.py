"""Dragon Quest I & II's layout (games/gbc/CGB-AEDJ.lua): each character boxed by its 8 by 8 cell in the message
window, which the game draws into the background map where the screen is scrolled; laid out when the tiles' ink
agrees with the page said; the game's screen or a Super Game Boy border by the picture's size; closed when the
window moves or changes. Invented text and table."""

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
SCRIPT = ROOT / "games/gbc/CGB-AEDJ.lua"
HEADER = b"DQ1&2\0\0\0\0\0\0AEDJ\x80"
TABLE = "# made up\nB0=　\n".encode()
END, WAIT, ROW, SPACE = 0xF7, 0xFA, 0xEF, 0xB0
A, I, KA, N = 0x24, 0x25, 0x29, 0x51          # あ い か ん by the order of the kana
INK, BLANK = 0x01, 0x00                        # tiles: one all ink, one blank
TOP = 12                                       # the window's frame's top row in the map


class Game:
    """The cartridge with two pages in bank 1, the pointer into it, the LCD's registers, and video memory with the
    window's frame in the map at 0x9800."""

    def __init__(self, left: int = 0, scx: int = 0, scy: int = 0):
        self.left = left
        self.cart = bytearray(0x8000)
        self.cart[0x134:0x134 + len(HEADER)] = HEADER
        first = bytes([END, A, I, SPACE, KA, ROW, N, WAIT])        # あい　か / ん
        second = bytes([I, A, END])                                # いあ
        self.cart[0x4100:0x4100 + len(first)] = first
        self.cart[0x4100 + len(first):0x4100 + len(first) + len(second)] = second
        self.ends = [0x4100 + len(first), 0x4100 + len(first) + len(second)]
        self.at = 0x4100
        self.lcdc, self.scx, self.scy = 0x91, scx, scy
        self.vram = bytearray(0x4000)
        self.vram[INK * 16:INK * 16 + 16] = b"\xff" * 16
        self.frame()

    def cell(self, row, col, tile):
        self.vram[0x1800 + 32 * (row % 32) + col % 32] = tile

    def frame(self):
        self.cell(TOP, self.left, 0x64)
        for k in range(1, 19):
            self.cell(TOP, self.left + k, 0x6A)
        self.cell(TOP, self.left + 19, 0x65)
        self.cell(TOP + 4, self.left, 0x66)

    def line(self, j, marks):
        """Line j (1 or 2) of the window: an inked cell for each 1."""
        for k in range(18):
            inked = k < len(marks) and marks[k] == "1"
            self.cell(TOP + (1 if j == 1 else 3), self.left + 1 + k, INK if inked else BLANK)

    def memory(self):
        io = bytearray(0x100)
        io[0x40], io[0x42], io[0x43] = self.lcdc, self.scy, self.scx
        chunks = {0xC806: bytes([1]), 0xC80F: self.at.to_bytes(2, "little"), 0xC200: bytes([A, 0xF0, 0, 0]),
                  0xFF00: bytes(io), 0x01000000: bytes(self.cart)}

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
        self.reader = rd.Reader(game.memory(), platform="gbc", game_id="CGB-AEDJ", data={"tbl": TABLE},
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


def first_page(game: Game, run: Run):
    game.line(1, "1101")
    game.line(2, "1")
    game.at = game.ends[0]
    run.tick(6)


def box(x, y):
    return [x, y, 8, 8]


def first_glyphs(dx=0, dy=0):
    line1 = [box(dx + 8 * k, dy + 8 * (TOP + 1)) for k in range(1, 5)]
    return line1 + [None, box(dx + 8, dy + 8 * (TOP + 3))]


def test_a_page_is_boxed_by_its_cells_in_the_window():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    assert run.said() == ["あい　か\nん"]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    assert layout["space"] == [160, 144]
    assert layout["box"] == [0, 96, 160, 40]
    assert layout["glyphs"] == first_glyphs()


def test_the_window_follows_the_scroll_round_the_map():
    game = Game(left=30, scx=240, scy=16)        # the frame from the map's column 30 on, round to column 17
    run = Run(game)
    run.tick()
    first_page(game, run)
    layout = run.layouts()[-1]
    assert layout["box"] == [0, 80, 160, 40]
    assert layout["glyphs"] == first_glyphs(-240 + 8 * 30, -16)


def test_the_super_game_boy_picture_has_the_screen_inside_its_border():
    game = Game()
    run = Run(game, size=(256, 224))
    run.tick()
    first_page(game, run)
    layout = run.layouts()[-1]
    assert layout["space"] == [256, 224]
    assert layout["box"] == [48, 136, 160, 40]
    assert layout["glyphs"] == first_glyphs(48, 40)


def test_a_picture_of_another_size_gets_no_layout():
    game = Game()
    run = Run(game, size=(320, 288))
    run.tick()
    first_page(game, run)
    assert run.said() == ["あい　か\nん"]
    assert run.layouts() == []


def test_ink_that_does_not_agree_gets_no_layout():
    game = Game()
    run = Run(game)
    run.tick()
    game.line(1, "111")                           # neither line has the page's rows
    game.line(2, "11")
    game.at = game.ends[0]
    run.tick(6)
    assert run.said() == ["あい　か\nん"]
    assert run.layouts() == []


def test_the_layout_closes_when_the_window_changes_and_comes_back_when_it_shows_the_page_again():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    assert run.layouts()[-1] is not None
    game.line(2, "")                              # the window cleared under the page
    run.tick(2)
    assert run.layouts()[-1] is None
    game.line(2, "1")                             # the same page shown again
    run.tick(2)
    assert run.layouts()[-1]["glyphs"] == first_glyphs()
    assert run.said() == ["あい　か\nん"]


def test_a_page_alone_on_the_second_line_has_the_row_before_it_as_earlier():
    game = Game()
    run = Run(game)
    run.tick()
    first_page(game, run)
    game.line(1, "1")                             # ん moved up; いあ typed on the second line
    game.line(2, "11")
    game.at = game.ends[1]
    run.tick(6)
    assert run.said() == ["あい　か\nん", "いあ"]
    layout = run.layouts()[-1]
    assert layout["glyphs"] == [box(8, 120), box(16, 120)]
    if rd.script_level() >= 2:                    # a runtime that gives `earlier`
        assert [e["glyphs"] for e in layout["earlier"]] == [[None] * 4 + [None, box(8, 104)]]


def test_without_video_memory_there_is_no_layout():
    game = Game()
    run = Run(game, video=False)
    run.tick()
    first_page(game, run)
    assert run.said() == ["あい　か\nん"]
    assert run.layouts() == []
