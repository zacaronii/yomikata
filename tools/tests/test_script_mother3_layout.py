"""Mother 3's layout (games/gba/AGB-A3UJ.lua): what was said last is laid out where BG0 shows it, a 10 by 10 cell a
character, 10 pixels apart from x 12 and 16 apart from y 128 in BG0's map, moved across by BG0's scroll and down by
the scroll of the band of lines the game's interrupt gives it (the first row shown from line 132, the second from
144). Which of a page's rows stands first is found by the cells holding their characters' pictures: a page's first rows, or its
last two once the window has scrolled. Closed where no place holds the stretch (the window cleared or a question's
answers drawn elsewhere), where BG0 is off or fading, and where the window closes. Invented characters, pictures and
pages."""
import hashlib
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/gba/AGB-A3UJ.lua"

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

TABLE = "# made up\n5E00=◆\nAC00=　\n".encode()
A, I, U, KA, SPACE, BULLET = 0x11B, 0x11D, 0x11F, 0x182, 0xAC, 0x5E     # あ い う カ (kana by rule), a space, ◆
ROW, WAIT, CLEAR, END = 0xFF01, 0xFF03, 0xFF00, 0xFFFF
FONT, MAP, TILES = 0x08CE39F8, 0x06006000, 0x06008000
GROUND, INK = 7, 15


def picture(word):
    """An invented 10-row picture for a character: ink in columns 1 to 8 from a hash; none for the space."""
    if word == SPACE:
        return [0] * 10
    bits = hashlib.sha256(word.to_bytes(2, "little")).digest()
    return [(int.from_bytes(bits[2 * r:2 * r + 2], "big") & 0x7F80) | 0x4000 for r in range(9)] + [0]


class Game:
    def __init__(self, words, at, rows=None):
        self.words, self.at, self.window = words, at, 1
        self.display, self.control, self.across, self.base, self.slide = 0x1F40, 0x0C48, 0, 0xF4, 0
        self.down = None                # BG0's vertical scroll as the interrupt leaves it: base + 12
        self.blend, self.amount, self.io = 0, 0, True
        self.rows = rows or {}          # the map's text rows: {map row: [words in its cells]}

    def memory(self):
        pixels = [[GROUND] * 256 for _ in range(256)]
        for map_row, words in self.rows.items():
            for column, word in enumerate(words):
                for r, bits in enumerate(picture(word)):
                    for c in range(10):
                        if bits >> (15 - c) & 1:
                            pixels[128 + 16 * map_row + r][12 + 10 * column + c] = INK
        tiles = bytearray(32 * 1024)
        for n in range(1024):
            tx, ty = n % 32, n // 32
            for y in range(8):
                for x in range(0, 8, 2):
                    tiles[32 * n + 4 * y + x // 2] = pixels[8 * ty + y][8 * tx + x] | pixels[8 * ty + y][8 * tx + x + 1] << 4
        screen = b"".join(struct.pack("<H", n | 12 << 12) for n in range(1024))
        font = bytearray(22 * 0x200)
        for word in set(self.words):
            if word < 0x200:
                font[22 * word + 2:22 * word + 22] = struct.pack(">10H", *picture(word))
        registers = bytearray(0x60)
        struct.pack_into("<H", registers, 0, self.display)
        struct.pack_into("<H", registers, 8, self.control)
        struct.pack_into("<HH", registers, 0x10, self.across, self.base + 12 if self.down is None else self.down)
        struct.pack_into("<H", registers, 0x50, self.blend)
        registers[0x54] = self.amount
        chunks = {0x02019ABC: struct.pack(f"<{len(self.words)}H", *self.words) + b"\xff\xff" * 8,
                  0x020196B8: struct.pack("<I", 0x02019ABC + 2 * self.at), 0x02005C00: bytes([self.window]),
                  0x080000A0: b"MOTHER3\0\0\0\0\0A3UJ", FONT: bytes(font), MAP: screen, TILES: bytes(tiles),
                  0x03004B06: struct.pack("<HH", self.base, self.slide)}
        if self.io:
            chunks[0x04000000] = bytes(registers)

        def read(address, size):
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="gba", game_id="AGB-A3UJ", data={"tbl": TABLE})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(240, 160)

    def tick(self, n=16):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            self.reader.frame(self.frame)
            self.events += self.reader.take()

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [None if e.get("closed") else {k: e[k] for k in ("space", "box", "glyphs")}
                for kind, e in self.events if kind == "layout"]


def cell(row, column, dx=0):
    return [12 + 10 * column + dx, (132, 144)[row], 10, 10]


# ◆あい / 　カう, then a wait and the window cleared, and the next page: いう
PAGE = [BULLET, A, I, ROW, SPACE, KA, U, WAIT, CLEAR, I, U, END]
SHOWN = {0: [BULLET, A, I], 1: [SPACE, KA, U]}


def test_a_page_is_laid_out_cell_by_cell_where_bg0_shows_it():
    run = Run(Game(PAGE, 7, SHOWN))
    run.tick(16)
    assert run.said() == ["◆あい\n　カう"]
    assert all(e.get("window") == "message" for kind, e in run.events if kind == "text")
    (lay,) = run.layouts()
    assert lay["space"] == [240, 160] and lay["box"] == [12, 132, 30, 22]
    assert lay["glyphs"] == [cell(0, 0), cell(0, 1), cell(0, 2), None, cell(1, 0), cell(1, 1), cell(1, 2)]


def test_bg0s_scroll_across_moves_it_and_the_bands_must_be_the_interrupt_s():
    game = Game(PAGE, 7, SHOWN)
    game.across = 4
    run = Run(game)
    run.tick(16)
    assert run.layouts()[0]["glyphs"][0] == cell(0, 0, -4)
    game.slide = 4                                       # the window scrolling: the first row leaves its band
    run.tick(2)
    assert run.layouts()[-1] is None
    game.slide, game.down = 0, 0                         # the interrupt not running: its bands aren't known
    run.tick(2)
    assert run.layouts()[-1] is None
    game.down = None
    run.tick(2)
    assert run.layouts()[-1]["glyphs"][0] == cell(0, 0, -4)


def test_once_the_window_has_scrolled_a_page_s_third_row_stands_in_its_second():
    # ◆あ / い / うカ: typed to the end of the third row; the window shows the second and third rows.
    words = [BULLET, A, ROW, I, ROW, U, KA, WAIT, END]
    game = Game(words, 2, {0: [BULLET, A]})
    run = Run(game)
    run.tick(16)                                       # the first row said and laid out
    game.at, game.rows = 4, {0: [BULLET, A], 1: [I]}
    run.tick(16)
    game.at, game.rows = 7, {0: [I], 1: [U, KA]}       # scrolled: the second row moved up, the third below it
    run.tick(16)
    assert run.said() == ["◆あ", "い", "うカ"]
    # い is followed up to the first row as the window scrolls, before うカ is said in the second.
    assert run.layouts() == [
        {"space": [240, 160], "box": cell(0, 0)[:2] + [20, 10], "glyphs": [cell(0, 0), cell(0, 1)]},
        {"space": [240, 160], "box": cell(1, 0), "glyphs": [cell(1, 0)]},
        {"space": [240, 160], "box": cell(0, 0), "glyphs": [cell(0, 0)]},
        {"space": [240, 160], "box": cell(1, 0)[:2] + [20, 10], "glyphs": [cell(1, 0), cell(1, 1)]}]


def test_it_closes_when_the_window_is_cleared_and_the_cells_no_longer_hold_it():
    game = Game(PAGE, 7, SHOWN)
    run = Run(game)
    run.tick(16)
    game.at, game.rows = 9, {}                          # past the clear: the window is empty
    run.tick(4)
    assert run.layouts()[-1] is None
    game.at, game.rows = 11, {0: [I, U]}                # the next page said and laid out
    run.tick(16)
    assert run.said()[-1] == "いう" and run.layouts()[-1]["glyphs"] == [cell(0, 0), cell(0, 1)]


def test_cells_that_do_not_hold_what_was_said_are_not_laid_out():
    game = Game(PAGE, 7, {0: [BULLET, A, I], 1: [SPACE, U, KA]})     # drawn otherwise than said
    run = Run(game)
    run.tick(16)
    assert run.said() == ["◆あい\n　カう"] and run.layouts() == []


@pytest.mark.parametrize("change", ["bg0 off", "fade", "blank", "no registers", "small picture"])
def test_no_layout_where_bg0_is_not_shown_plainly_or_can_not_be_read(change):
    game = Game(PAGE, 7, SHOWN)
    if change == "bg0 off":
        game.display = 0x1E40
    elif change == "fade":
        game.blend, game.amount = 0x00C1, 8
    elif change == "blank":
        game.display = 0x1FC0
    elif change == "no registers":
        game.io = False
    run = Run(game)
    if change == "small picture":
        run.reader.picture(160, 144)
    run.tick(16)
    assert run.said() == ["◆あい\n　カう"] and run.layouts() == []


def test_a_fade_after_it_is_laid_out_closes_it_and_the_window_closing_too():
    game = Game(PAGE, 7, SHOWN)
    run = Run(game)
    run.tick(16)
    game.blend, game.amount = 0x00C1, 8
    run.tick(2)
    assert run.layouts()[-1] is None
    game.blend, game.amount = 0, 0
    run.tick(2)
    assert run.layouts()[-1] is not None
    game.window = 0
    run.tick(2)
    assert run.layouts()[-1] is None
