"""Pocket Monsters Aka, Ao and Midori's layout (games/gb/GB-29D07340.lua and its two copies): each character boxed by
its cell in the message window, where the LCD's window shows the screen's copy, once video memory holds the page;
the game's screen in the middle of a Super Game Boy border or the whole picture, by the picture's size; closed when
the window moves, changes or hides. Invented text and table."""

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
GAMES = {
    "GB-29D07340": b"POKEMON RED\0\0\0\0\0" + b"01\x03\x03\x04\x03\x00\x33\x00\x32",
    "GB-65EF364B": b"POKEMON BLUE\0\0\0\0" + b"01\x03\x03\x04\x03\x00\x33\x00\xE5",
    "GB-923D46DD": b"POKEMON GREEN\0\0\0" + b"01\x03\x03\x04\x03\x00\x33\x00\x9C",
}
TABLE = "7F=　\n80=あ\n81=い\n82=か\n83=ん\n".encode()
SCREEN, WIDTH = 0xC3A0, 20
BLANK, ARROW = 0x7F, 0xEE


class Game:
    """The screen's copy in work RAM with the message window on its last six rows, the LCD's registers, and the
    window's map in video memory as the game last sent it."""

    def __init__(self, header: bytes):
        self.header = header
        self.copy = bytearray([BLANK] * (WIDTH * 18))
        self.wy, self.wx, self.lcdc = 0, 7, 0xE3
        self.vram = bytearray(0x2000)
        row = lambda r, a, b, c: bytes([a] + [b] * 18 + [c])    # noqa: E731
        self.copy[WIDTH * 12:WIDTH * 13] = row(12, 0x79, 0x7A, 0x7B)
        for r in range(13, 17):
            self.copy[WIDTH * r:WIDTH * (r + 1)] = row(r, 0x7C, BLANK, 0x7C)
        self.copy[WIDTH * 17:WIDTH * 18] = row(17, 0x7D, 0x7A, 0x7E)

    def write(self, row: int, column: int, codes: bytes):
        self.copy[WIDTH * row + column:WIDTH * row + column + len(codes)] = codes

    def send(self):
        """The game sends the copy to the window's map (0x9C00, LCDC bit 6 set)."""
        for r in range(18):
            self.vram[0x1C00 + 32 * r:0x1C00 + 32 * r + WIDTH] = self.copy[WIDTH * r:WIDTH * (r + 1)]

    def memory(self):
        io = bytearray(0x100)
        io[0x40], io[0x4A], io[0x4B] = self.lcdc, self.wy, self.wx
        chunks = {0x0134: self.header, 0xC000: bytes(0x3A0) + bytes(self.copy), 0xFF00: bytes(io)}

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(256, 224), video: bool = True, game_id: str = "GB-29D07340"):
        self.game, self.frame, self.events = game, 0, []
        self.regions = {"vram": bytes(game.vram)} if video else {}
        script = ROOT / f"games/gb/{game_id}.lua"
        self.reader = rd.Reader(game.memory(), platform="gb", game_id=game_id, data={"tbl": TABLE},
                                regions=self.regions)
        self.reader.load(bundle(script), script.name)
        self.reader.picture(*size)
        self.video = video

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


def a_page(game: Game, sent: bool = True):
    """あい か / ん, the dakuten over か, the arrow up: the page waits."""
    game.write(14, 1, bytes([0x80, 0x81, BLANK, 0x82]))
    game.write(13, 4, bytes([0xE5]))
    game.write(16, 1, bytes([0x83]))
    game.write(16, 18, bytes([ARROW]))
    if sent:
        game.send()


def cells(x, y, columns):
    return [None if c is None else [x + 8 * c[0], y + 8 * (c[1] - 1), 8, 16] for c in columns]


PAGE = [(1, 14), (2, 14), (3, 14), (4, 14), None, (1, 16)]


@pytest.mark.parametrize("game_id", sorted(GAMES))
def test_a_page_is_boxed_inside_the_super_game_boy_border(game_id):
    game = Game(GAMES[game_id])
    run = Run(game, game_id=game_id)
    run.tick()
    a_page(game)
    run.tick(2)
    assert run.said() == ["あい　が\nん"]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    assert layout["space"] == [256, 224]
    assert layout["box"] == [48, 40 + 96, 160, 48]
    assert layout["glyphs"] == cells(48, 40, PAGE)


def test_without_the_border_the_picture_is_the_game_screen():
    game = Game(GAMES["GB-29D07340"])
    run = Run(game, size=(160, 144))
    run.tick()
    a_page(game)
    run.tick(2)
    layout = run.layouts()[-1]
    assert layout["space"] == [160, 144]
    assert layout["box"] == [0, 96, 160, 48]
    assert layout["glyphs"] == cells(0, 0, PAGE)


def test_a_picture_of_another_size_gets_no_layout():
    game = Game(GAMES["GB-29D07340"])
    run = Run(game, size=(320, 288))
    run.tick()
    a_page(game)
    run.tick(5)
    assert run.said() == ["あい　が\nん"]
    assert run.layouts() == []


def test_a_page_is_laid_out_once_video_memory_holds_it_or_after_settling_without_it():
    game = Game(GAMES["GB-29D07340"])
    run = Run(game)
    run.tick()
    a_page(game, sent=False)
    run.tick(5)
    assert run.said() == ["あい　が\nん"] and run.layouts() == []
    game.send()
    run.tick()
    assert run.layouts()[-1]["glyphs"] == cells(48, 40, PAGE)

    game = Game(GAMES["GB-29D07340"])
    run = Run(game, video=False)
    run.tick()
    a_page(game, sent=False)
    run.tick(3)
    assert run.layouts() == []
    run.tick(2)
    assert run.layouts()[-1]["glyphs"] == cells(48, 40, PAGE)


def test_the_boxes_stand_with_the_window_and_close_when_it_moves_changes_or_hides():
    game = Game(GAMES["GB-29D07340"])
    run = Run(game)
    run.tick()
    a_page(game)
    run.tick(2)
    assert run.layouts()[-1] is not None
    game.write(16, 18, bytes([0x7A]))                         # the arrow blinks: still laid out
    game.send()
    run.tick(3)
    assert run.layouts()[-1] is not None
    game.wy = 8                                               # the window moves: closed, and stays closed
    run.tick(3)
    assert run.layouts()[-1] is None
    n = len(run.layouts())
    game.wy = 0
    game.write(16, 2, bytes([0x80]))                          # the next page types: still closed
    game.send()
    run.tick(5)
    assert len(run.layouts()) == n
    game.wy = 0x90                                            # hidden: its rows said, with no place
    run.tick(5)
    assert run.said() == ["あい　が\nん", "あい　が\nんあ"]
    assert len(run.layouts()) == n
