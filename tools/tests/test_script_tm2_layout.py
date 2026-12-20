"""Tengai Makyou II's layout (games/pce-cd/PCECD-92261ECE.lua): the message window is a frame of tiles on the BAT
(64 by 32 cells), its top left corner a tile of its own with the top's tile right of it and the side's below; the
screen shows the map scrolled by the words the game gives the chip (kept in RAM at $220C and $2210). A page's row r
starts two cells right of the corner and 1 + 2r below it, its characters 12 dots apart in rows 16 high. Laid out
once the window has stood a few frames with each character's cells drawn; closed when the page moves on, the
window goes or the screen scrolls. Invented text."""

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
SCRIPT = ROOT / "games/pce-cd/PCECD-92261ECE.lua"
TABLE = 0x4E8E                            # in the card's RAM (0xD0000)
TABLE_START = b"\x81\x40\x81\x42\x81\x75\x81\x76"
BUILD = (b"\x81\x40\x81\x62\x91\xE5\x90\x6C\x8E\x71\x97\x6C\x8C\xA9\x93\x56"
         b"\x90\x5F\x93\x81\x8D\x95\x91\xBA\x8D\x91\x90\x85\x8E\xE8\x88\xEA")
CORNER, TOP, SIDE, BLANK, INK = 0x0C9, 0x0CA, 0x0D1, 0x0C8, 0x200
MESSAGE = 0x100                           # where the invented message is in the card's RAM


class Game:
    """The console's 8 KB at 0x1F0000 (where the window has got to, the scroll), the card's RAM and the BAT."""

    def __init__(self, sx: int = 0, sy: int = 0):
        self.ram = bytearray(0x2000)
        self.card = bytearray(0x10000)
        self.card[TABLE:TABLE + len(TABLE_START)] = TABLE_START
        self.card[TABLE + 0x80:TABLE + 0x80 + len(BUILD)] = BUILD
        self.vram = bytearray(0x10000)
        self.scroll(sx, sy)

    def scroll(self, sx: int, sy: int):
        self.ram[0x020C:0x020E] = sx.to_bytes(2, "little")
        self.ram[0x0210:0x0212] = sy.to_bytes(2, "little")

    def message(self, rows, wait: bool = True):
        """The page's rows unpacked after a message's end; the window stands on its wait if `wait`."""
        body = b"\x0D".join(r.encode("shift_jis") for r in rows) + b"\x12\x00"
        self.card[MESSAGE - 1] = 0x00
        self.card[MESSAGE:MESSAGE + len(body)] = body
        at = MESSAGE + len(body) - 2 if wait else MESSAGE
        self.ram[0x0095:0x0097] = (0xE000 + at).to_bytes(2, "little")

    def put(self, row: int, col: int, tile: int):
        a = 2 * ((row % 32) * 64 + col % 64)
        self.vram[a:a + 2] = tile.to_bytes(2, "little")

    def window(self, top: int = 21, left: int = 0, right: int = 31, bottom: int = 27, rows=("",)):
        self.put(top, left, CORNER)
        for c in range(left + 1, right):
            self.put(top, c, TOP)
        for r in range(top + 1, bottom):
            self.put(r, left, SIDE)
            for c in range(left + 1, right):
                self.put(r, c, BLANK)
        for k, line in enumerate(rows):
            for j, ch in enumerate(line):
                if ch != "　":
                    for c in range(left + 2 + 12 * j // 8, left + 2 + (12 * j + 11) // 8 + 1):
                        self.put(top + 1 + 2 * k, c, INK)
                        self.put(top + 2 + 2 * k, c, INK + 1)

    def clear(self):
        self.vram[:] = bytes(len(self.vram))

    def memory(self):
        ram, card = bytes(self.ram), bytes(self.card)

        def read(address: int, size: int) -> bytes:
            if 0x1F0000 <= address < 0x1F2000:
                return ram[address - 0x1F0000:address - 0x1F0000 + size]
            if 0xD0000 <= address < 0xE0000:
                return card[address - 0xD0000:address - 0xD0000 + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(256, 240), video: bool = True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        self.reader = rd.Reader(game.memory(), platform="pce-cd", game_id="PCECD-92261ECE", regions=self.regions)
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
    """The page's boxes for a window whose corner shows at x0, y0."""
    return [[x0 + 16 + 12 * c, y0 + 8, 12, 16] for c in range(4)] + [None, [x0 + 16, y0 + 24, 12, 16]]


def started(game: Game, **kw):
    game.window(rows=ROWS)
    game.message(ROWS)
    run = Run(game, **kw)
    run.tick(30)
    return run


def test_a_page_standing_is_boxed_where_the_scroll_shows_it():
    run = started(Game())
    assert run.said() == [PAGE]
    (text,) = [e for _, kind, e in run.events if kind == "text"]
    assert text["window"] == "message"
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["space"] == [256, 240]
    assert lay["box"] == [16, 176, 48, 32]
    assert lay["glyphs"] == boxes(0, 168)


def test_the_map_wraps_round_at_its_size():
    run = started(Game(sx=8 * 60, sy=8 * 30))          # column 0 at 512 - 480, row 21 at 168 - 240 + 256
    (lay,) = run.layouts()
    assert lay["glyphs"] == boxes(32, 184)


def test_a_page_beginning_with_blanks_keeps_its_characters_where_they_show():
    rows = ("　あ", "い")
    game = Game()
    game.window(rows=rows)
    game.message(rows)
    run = Run(game)
    run.tick(30)
    assert run.said() == ["あ\nい"]
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[28, 176, 12, 16], None, [16, 192, 12, 16]]


def test_a_page_not_drawn_yet_gets_no_layout():
    game = Game()
    game.window(rows=("あい",))                          # the window shows only part of the page
    game.message(ROWS)
    run = Run(game)
    run.tick(30)
    assert run.said() == [PAGE] and run.layouts() == []
    game.window(rows=ROWS)
    run.tick(10)
    assert run.layouts()[0]["glyphs"] == boxes(0, 168)


def test_a_scroll_closes_the_layout_and_it_comes_back_where_the_window_shows():
    game = Game()
    run = started(game)
    game.scroll(0, 8)
    run.tick(10)
    assert run.layouts()[1] is None
    assert run.layouts()[2]["glyphs"] == boxes(0, 160)
    assert run.said() == [PAGE]


def test_the_page_moving_on_or_the_window_going_closes_the_layout():
    game = Game()
    run = started(game)
    game.message(ROWS, wait=False)
    run.tick(3)
    assert run.layouts()[1:] == [None]
    game.message(ROWS)
    run.tick(30)
    assert run.said() == [PAGE, PAGE] and run.layouts()[-1]["glyphs"] == boxes(0, 168)
    game.clear()
    run.tick(3)
    assert run.layouts()[-1] is None


def test_another_picture_size_or_no_video_memory_gets_no_layout():
    run = started(Game(), size=(320, 240))
    assert run.said() == [PAGE] and run.layouts() == []
    run = started(Game(), video=False)
    assert run.said() == [PAGE] and run.layouts() == []
