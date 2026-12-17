"""Pocket Monsters Kin and Gin's layout (games/gbc/CGB-AAUJ.lua and CGB-AAXJ.lua): each character boxed by its cell,
its marks' row above it, where the background's scroll shows the screen's copy, once the map in video memory holds
the window's rows and the window shows the page said; the game's screen or a Super Game Boy border by the picture's
size; closed when the window moves, changes or goes. Invented text and table."""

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
    "CGB-AAUJ": b"POKEMON_GLDAAUJ\x80" b"01\x03\x10\x05\x03\x00\x33\x00\x48",
    "CGB-AAXJ": b"POKEMON_SLVAAXJ\x80" b"01\x03\x10\x05\x03\x00\x33\x00\x27",
}
TABLE = "7F=　\n80=あ\n81=い\n82=か\n83=ん\n".encode()
WIDTH, BLANK, ARROW = 20, 0x7F, 0xEE


class Game:
    """The screen's copy in work RAM, the background's scroll, and the map at 0x9800 as the game last sent it."""

    def __init__(self, header: bytes, scx: int = 0, scy: int = 0):
        self.header = header
        self.copy = bytearray([BLANK] * (WIDTH * 18))
        self.scx, self.scy, self.lcdc = scx, scy, 0xE3
        self.vram = bytearray(0x4000)
        row = lambda a, b, c: bytes([a] + [b] * 18 + [c])    # noqa: E731
        self.copy[WIDTH * 12:WIDTH * 13] = row(0x79, 0x7A, 0x7B)
        for r in range(13, 17):
            self.copy[WIDTH * r:WIDTH * (r + 1)] = row(0x7C, BLANK, 0x7C)
        self.copy[WIDTH * 17:WIDTH * 18] = row(0x7D, 0x7A, 0x7E)

    def write(self, row: int, column: int, codes: bytes):
        self.copy[WIDTH * row + column:WIDTH * row + column + len(codes)] = codes

    def send(self):
        """The game sends the copy to the map where the scroll shows it."""
        top, left = self.scy // 8, self.scx // 8
        for r in range(18):
            for c in range(WIDTH):
                self.vram[0x1800 + 32 * ((top + r) % 32) + (left + c) % 32] = self.copy[WIDTH * r + c]

    def memory(self):
        io = bytearray(0x100)
        io[0x40], io[0x42], io[0x43], io[0x4A] = self.lcdc, self.scy, self.scx, 0x90
        chunks = {0x0134: self.header, 0xC3A0: bytes(self.copy), 0xFF00: bytes(io)}

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, game_id: str, size=(160, 144), video: bool = True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        script = ROOT / f"games/gbc/{game_id}.lua"
        self.reader = rd.Reader(game.memory(), platform="gbc", game_id=game_id, data={"tbl": TABLE},
                                regions=self.regions)
        self.reader.load(bundle(script), script.name)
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


def a_page(game: Game, sent: bool = True):
    """あい か / ん, the dakuten over か, the arrow up: the page waits."""
    game.write(14, 1, bytes([0x80, 0x81, BLANK, 0x82]))
    game.write(13, 4, bytes([0xE5]))
    game.write(16, 1, bytes([0x83]))
    game.write(17, 18, bytes([ARROW]))
    if sent:
        game.send()


PAGE = [(1, 14), (2, 14), (3, 14), (4, 14), None, (1, 16)]


def cells(x, y):
    return [None if c is None else [x + 8 * c[0], y + 8 * (c[1] - 13), 8, 16] for c in PAGE]


@pytest.mark.parametrize("game_id", sorted(GAMES))
def test_a_page_is_boxed_in_the_window_on_the_screen(game_id):
    game = Game(GAMES[game_id])
    run = Run(game, game_id)
    game.send()
    run.tick()
    a_page(game)
    run.tick(3)
    assert run.said() == ["あい　が\nん"]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    assert layout["space"] == [160, 144]
    assert layout["box"] == [0, 96, 160, 48]
    assert layout["glyphs"] == cells(0, 96)


def test_the_window_where_the_scroll_shows_the_copy_round_the_map():
    game = Game(GAMES["CGB-AAUJ"], scx=200, scy=164)   # the copy from the map's column 25, row 20, wrapping
    run = Run(game, "CGB-AAUJ")
    game.send()
    run.tick()
    a_page(game)
    run.tick(3)
    layout = run.layouts()[-1]
    assert layout["box"] == [0, 92, 160, 48]           # 4 lines up: the scroll stands mid-row
    assert layout["glyphs"] == cells(0, 92)


def test_a_scroll_between_two_cells_across_gets_no_layout():
    game = Game(GAMES["CGB-AAUJ"], scx=4)
    run = Run(game, "CGB-AAUJ")
    game.send()
    run.tick()
    a_page(game)
    run.tick(3)
    assert run.said() == ["あい　が\nん"]
    assert run.layouts() == []


def test_the_super_game_boy_picture_has_the_screen_inside_its_border():
    game = Game(GAMES["CGB-AAXJ"])
    run = Run(game, "CGB-AAXJ", size=(256, 224))
    game.send()
    run.tick()
    a_page(game)
    run.tick(3)
    layout = run.layouts()[-1]
    assert layout["space"] == [256, 224]
    assert layout["box"] == [48, 136, 160, 48]
    assert layout["glyphs"] == cells(48, 136)


def test_a_picture_of_another_size_or_no_video_memory_gets_no_layout():
    for size, video in (((320, 288), True), ((160, 144), False)):
        game = Game(GAMES["CGB-AAUJ"])
        run = Run(game, "CGB-AAUJ", size=size, video=video)
        game.send()
        run.tick()
        a_page(game)
        run.tick(5)
        assert run.said() == ["あい　が\nん"]
        assert run.layouts() == []


def test_laid_out_once_the_map_holds_the_page():
    game = Game(GAMES["CGB-AAUJ"])
    run = Run(game, "CGB-AAUJ")
    game.send()
    run.tick()
    a_page(game, sent=False)
    run.tick(5)
    assert run.said() == ["あい　が\nん"]
    assert run.layouts() == []
    game.send()
    run.tick(2)
    assert run.layouts()[-1]["glyphs"] == cells(0, 96)


def test_the_next_page_typing_closes_the_layout_and_the_blinking_arrow_does_not():
    game = Game(GAMES["CGB-AAUJ"])
    run = Run(game, "CGB-AAUJ")
    game.send()
    run.tick()
    a_page(game)
    run.tick(3)
    game.write(17, 18, bytes([0x7A]))                  # the arrow blinks off
    game.send()
    run.tick(2)
    assert run.layouts()[-1] is not None
    game.write(14, 1, bytes([BLANK] * 4))              # the window cleared, the next page typing
    game.write(13, 4, bytes([BLANK]))
    game.write(16, 1, bytes([BLANK]))
    game.write(14, 1, bytes([0x83]))
    game.send()
    run.tick(3)
    assert run.layouts()[-1] is None
    assert run.said() == ["あい　が\nん"]
