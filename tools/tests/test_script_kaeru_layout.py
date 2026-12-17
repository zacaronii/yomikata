"""Kaeru no Tame ni Kane wa Naru's layout (games/gb/GB-7F805941.lua): the message box is a band the game's STAT
handler sets apart line by line (its first and last lines and its scroll in HRAM), showing the map at 0x9800's rows
18 to 22; each character is boxed by its 8 by 8 cell on rows 19 and 21 when the cells' ink agrees with the page
said; closed when the band moves or changes. Invented text and table."""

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
SCRIPT = ROOT / "games/gb/GB-7F805941.lua"
HEADER = b"KAERUNOTAMENI\0\0\0\0\0\0\x03\x04\x02\x00\x01\x00\x0A"
TABLE = "0000=あ\n0001=い\n0002=か\n0003=ん\n".encode()
BLANK, INK, EMPTY = 0x54, 0x01, 0x00     # a blank cell in the page; tiles (from 0x9000): one all ink, one blank


class Game:
    """The page unpacked in work RAM (two rows of 18 cells, a list of codes), the pen's place, the STAT handler's
    bytes, and the map at 0x9800 with the box's rows."""

    def __init__(self, top: int = 87, end: int = 127, mode: int = 0, down: int = None):
        self.cells = bytearray([BLANK] * 36)
        self.codes = [0x0000, 0x0001, 0x0002, 0x0003]
        self.where = 0x9A60
        self.top, self.end, self.mode = top, end, mode
        self.down = (144 - (top + 1)) % 256 if down is None else down
        self.vram = bytearray(0x2000)
        self.vram[0x1000 + INK * 16:0x1000 + INK * 16 + 16] = b"\xff" * 16

    def page(self, first: str, second: str):
        """Each row's cells by number into the list (a digit), "." for a blank."""
        for r, row in enumerate((first, second)):
            for c in range(18):
                ch = row[c] if c < len(row) else "."
                self.cells[18 * r + c] = BLANK if ch == "." else int(ch)

    def draw(self, first: str = None, second: str = None):
        """The map's cells on rows 19 and 21 as the page has them (or as given)."""
        rows = (first, second) if first is not None else (None, None)
        for j, row in enumerate((19, 21)):
            for c in range(18):
                if rows[j] is None:
                    inked = self.cells[18 * j + c] != BLANK
                else:
                    inked = c < len(rows[j]) and rows[j][c] == "1"
                self.vram[0x1800 + 32 * row + 1 + c] = INK if inked else EMPTY

    def memory(self):
        listed = b"".join(code.to_bytes(2, "big") for code in self.codes) + b"\xff\xff"
        hram = bytearray(0x7F)                    # 0xFF80 to 0xFFFE; then IE, the STAT interrupt on
        hram[0x3C], hram[0x3E], hram[0x3F], hram[0x40] = self.mode, self.top, self.end, self.down
        io = bytearray(0x80)
        io[0x40], io[0x41] = 0xE3, 0x48
        chunks = {0x0134: HEADER, 0xC280: self.where.to_bytes(2, "big") + b"\x01", 0xC4EE: listed + bytes(128),
                  0xCAC2: bytes(self.cells), 0xFF00: bytes(io), 0xFF80: bytes(hram) + b"\x02"}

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
        self.reader = rd.Reader(game.memory(), platform="gb", game_id="GB-7F805941", data={"tbl": TABLE},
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


PAGE = "あい　か\nん"


def a_page(game: Game, run: Run, drawn: bool = True):
    """あい か / ん: the page changes, the pen moves as it types, then all of it stands."""
    run.tick()
    game.page("01.2", "3")
    run.tick()
    game.where += 1
    if drawn:
        game.draw()
    run.tick(12)


def boxes(top):
    """The page's boxes for a band whose first line is `top` (the map's row 18)."""
    line1, line2 = top + 8, top + 24
    return [[8 * c, line1, 8, 8] for c in range(1, 5)] + [None, [8, line2, 8, 8]]


def test_a_page_is_boxed_by_its_cells_in_the_band():
    game = Game()
    run = Run(game)
    a_page(game, run)
    assert run.said() == [PAGE]
    assert [e["window"] for _, kind, e in run.events if kind == "text"] == ["message"]
    layout = run.layouts()[-1]
    assert layout["space"] == [160, 144]
    assert layout["box"] == [0, 88, 160, 40]
    assert layout["glyphs"] == boxes(88)


@pytest.mark.parametrize("top", [0, 43])
def test_the_band_at_the_top_and_in_the_middle(top):
    game = Game(top=top, end=top + 40)
    run = Run(game)
    a_page(game, run)
    layout = run.layouts()[-1]
    assert layout["box"] == [0, top + 1, 160, 40]
    assert layout["glyphs"] == boxes(top + 1)


def test_no_band_or_another_mode_gets_no_layout():
    for game in (Game(top=20, end=20), Game(mode=3)):
        run = Run(game)
        a_page(game, run)
        assert run.said() == [PAGE]
        assert run.layouts() == []


def test_a_band_still_opening_gets_no_layout():
    game = Game(top=105, end=109, down=56)        # the box opening from its middle: its rows not all shown
    run = Run(game)
    a_page(game, run)
    assert run.layouts() == []
    for top in range(103, 86, -2):                # opening a line each way a frame, the scroll the same
        game.top, game.end = top, 214 - top       # 87 and 127 once open
        run.tick()
        assert run.layouts() == [] or run.layouts()[-1] is None
    run.tick(2)                                   # open and standing
    assert run.layouts()[-1]["glyphs"] == boxes(88)


def test_cells_that_do_not_agree_get_no_layout_and_the_next_page_typing_closes_it():
    game = Game()
    run = Run(game)
    run.tick()
    game.page("01.2", "3")
    run.tick()
    game.where += 1
    game.draw("1011", "1")                         # a blank inked, a character not
    run.tick(12)
    assert run.said() == [PAGE]
    assert run.layouts() == []
    game.draw()
    run.tick(2)
    assert run.layouts()[-1]["glyphs"] == boxes(88)
    game.draw("1", "")                             # the next page typing over it
    run.tick()
    assert run.layouts()[-1] is None


def test_a_picture_of_another_size_or_no_video_memory_gets_no_layout():
    for size, video in (((320, 288), True), ((160, 144), False)):
        game = Game()
        run = Run(game, size=size, video=video)
        a_page(game, run)
        assert run.said() == [PAGE]
        assert run.layouts() == []
