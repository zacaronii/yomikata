"""Momotarou Densetsu II's layout (games/pce/PCE-D9E1549A.lua): the message window is a frame of tiles on the
BAT (64 by 32 cells), its text two cells to a character; the screen shows the map scrolled by the words the vblank
gives the chip (kept in RAM at $222F and $2231, held while $2091 isn't 0). Each character is boxed 8 by 16 where
its pair of cells shows, round the map; closed when the window or the scroll changes. Invented text."""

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
SCRIPT = ROOT / "games/pce/PCE-D9E1549A.lua"
BUILD = b"\x88\xC0\xFF\xD0\xF5\xEE\x6C\x33\xEE\x6F\x33\xCA\xD0\xEC\x60"
KANA = "　。「」、・をぁぃぅぇぉゃゅょっーあいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわん"
TOP_LEFT, TOP, TOP_RIGHT, LEFT, RIGHT, BOTTOM_LEFT, BLANK = 0x081, 0x088, 0x082, 0x085, 0x086, 0x083, 0x080


def tiles(ch: str):
    """A hiragana's top and bottom tiles: from 0x180, rows of 16 tops then 16 bottoms."""
    i = KANA.index(ch)
    bottom = 0x180 + (i // 16) * 0x20 + 0x10 + i % 16
    return bottom - 0x10, bottom


class Game:
    """The console's RAM at 0x1F0000 (the build's routine, the scroll's copy, the hold byte) and the BAT."""

    def __init__(self, sx: int = 0, sy: int = 16):
        self.ram = bytearray(0x2000)
        self.ram[0x1370:0x1370 + len(BUILD)] = BUILD
        self.vram = bytearray(0x10000)
        self.scroll(sx, sy)

    def scroll(self, sx: int, sy: int):
        self.ram[0x022F:0x0231] = sx.to_bytes(2, "little")
        self.ram[0x0231:0x0233] = sy.to_bytes(2, "little")

    def hold(self, on: bool):
        self.ram[0x0091] = 1 if on else 0

    def put(self, row: int, col: int, tile: int):
        a = 2 * ((row % 32) * 64 + col % 64)
        self.vram[a:a + 2] = tile.to_bytes(2, "little")

    def window(self, top: int = 20, left: int = 10, right: int = 21, bottom: int = 27, rows=("",)):
        self.put(top, left, TOP_LEFT)
        for c in range(left + 1, right):
            self.put(top, c, TOP)
        self.put(top, right, TOP_RIGHT)
        for r in range(top + 1, bottom):
            self.put(r, left, LEFT)
            self.put(r, right, RIGHT)
            for c in range(left + 1, right):
                self.put(r, c, BLANK)
        self.put(bottom, left, BOTTOM_LEFT)
        for c in range(left + 1, right + 1):
            self.put(bottom, c, TOP)
        for k, line in enumerate(rows):
            for j, ch in enumerate(line):
                if ch != "　":
                    t, b = tiles(ch)
                    self.put(top + 2 + 2 * k, left + 1 + j, t)
                    self.put(top + 3 + 2 * k, left + 1 + j, b)

    def clear(self):
        self.vram[:] = bytes(len(self.vram))

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            if 0x1F0000 <= address < 0x1F2000:
                return ram[address - 0x1F0000:address - 0x1F0000 + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(256, 240), video: bool = True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        self.reader = rd.Reader(game.memory(), platform="pce", game_id="PCE-D9E1549A", regions=self.regions)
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


ROWS = ("あい　か", "ん")
PAGE = "あい　か\nん"


def boxes(x0: int, y0: int):
    """The page's boxes for a window whose top left corner shows at x0, y0: its text from the second row down."""
    return [[x0 + 8 * c, y0 + 16, 8, 16] for c in range(1, 5)] + [None, [x0 + 8, y0 + 32, 8, 16]]


def test_a_page_standing_is_boxed_where_the_scroll_shows_it():
    game = Game(sx=0, sy=16)
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    assert run.said() == [PAGE]
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["space"] == [256, 240]
    assert lay["box"] == [80, 144, 96, 64]
    assert lay["glyphs"] == boxes(80, 144)


def test_the_map_wraps_round_at_its_size():
    """Scrolled down past the map's end the window shows from row 0 again: 32 rows of 8 lines round."""
    game = Game(sx=0, sy=240)
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    (lay,) = run.layouts()
    assert lay["box"] == [80, 176, 96, 64] and lay["glyphs"] == boxes(80, 176)


def test_the_scroll_across_wraps_and_a_window_off_the_screen_gets_none():
    game = Game(sx=8 * 60, sy=16)                    # column 10 shows at 8 * (10 + 4) = 112
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    (lay,) = run.layouts()
    assert lay["box"][:2] == [112, 144]
    off = Game(sx=8 * 40, sy=16)                     # column 10 is 30 columns left of the screen: round to 272
    off.window(rows=ROWS)
    run = Run(off)
    run.tick(30)
    assert run.said() == [PAGE] and run.layouts() == []


def test_while_the_scroll_is_held_nothing_is_laid_out_and_a_layout_closes():
    game = Game()
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    assert len(run.layouts()) == 1
    game.hold(True)
    run.tick(5)
    assert run.layouts()[1:] == [None]
    game.hold(False)
    run.tick(5)
    assert run.layouts()[2]["glyphs"] == boxes(80, 144)


def test_a_scroll_closes_the_layout_and_it_comes_back_where_the_window_shows():
    game = Game()
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    game.scroll(0, 24)
    run.tick(3)
    assert run.layouts()[1] is None
    assert run.layouts()[2]["box"][:2] == [80, 136]
    assert run.said() == [PAGE]


def test_the_next_page_typing_gets_no_layout_until_it_is_said():
    game = Game()
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    game.window(rows=("か",))
    run.tick(5)
    assert run.layouts()[1:] == [None]             # typing: closed, not laid out over the old page's boxes
    game.window(rows=("かい",))
    run.tick(30)
    assert run.said() == [PAGE, "かい"]
    assert run.layouts()[-1]["glyphs"] == [[88, 160, 8, 16], [96, 160, 8, 16]]


def test_the_window_going_closes_the_layout():
    game = Game()
    game.window(rows=ROWS)
    run = Run(game)
    run.tick(30)
    game.clear()
    run.tick(2)
    assert run.layouts() == [run.layouts()[0], None]


def test_another_picture_size_or_no_video_memory_gets_no_layout():
    game = Game()
    game.window(rows=ROWS)
    run = Run(game, size=(320, 240))
    run.tick(30)
    assert run.said() == [PAGE] and run.layouts() == []
    run = Run(game, video=False)
    run.tick(30)
    assert run.said() == [] and run.layouts() == []
