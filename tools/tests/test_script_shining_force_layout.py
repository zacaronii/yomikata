"""Shining Force's layout (games/md/G-5512.lua): the talk window on plane A, placed where the VDP's registers, its
horizontal scroll table and VSRAM show it; a glyph's box its picture across and its text row's 16 rows down (the
font's cell); closed when the colours fade, the screen is off, a plane scrolls by line, and where the host
gives no registers. The pictures and the rows are made up for the test."""

import hashlib
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle
from yomikata.romfont import text_hash

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/md/G-5512.lua"
BLANK = 1664
ROW, COLUMN = 20, 3                          # the window's first text cell on plane A
LINE = "あ　い"


def picture(character):
    """A made-up picture 7 pixels wide, 16 rows of a byte, inked from row 2 to row 12."""
    rows = bytearray(16)
    rows[2:13] = hashlib.sha256(character.encode()).digest()[:11]
    rows[2] = rows[12] = 0xFE
    return bytes(b & 0xFE for b in rows)


def tiles(rows):
    """Two tiles, one over the other, 4 bits a pixel: ink 1 on the window's colour 13."""
    return b"".join(bytes((1 if b >> (7 - x) & 1 else 13) << 4 | (1 if b >> (6 - x) & 1 else 13) for x in range(0, 8, 2))
                    for b in rows)


class Game:
    def __init__(self):
        self.registers = bytearray(0x20)
        for n, v in {1: 0x64, 2: 0x30, 3: 0x38, 4: 0x07, 5: 0x78, 13: 0x3D, 15: 0x02, 16: 0x01}.items():
            self.registers[n] = v
        self.hscroll, self.vscroll = 0, 0
        self.ink, self.back = 0x0EEE, 0x0000
        self.regions = True

    def memory(self):
        vram = bytearray(0x10000)
        vram[32 * BLANK:32 * BLANK + 32] = b"\xdd" * 32
        letters = sorted(set(LINE) - {"　"})
        for k, letter in enumerate(letters):
            vram[32 * (BLANK + 1 + 2 * k):32 * (BLANK + 3 + 2 * k)] = tiles(picture(letter))
        cells = []
        for c in LINE:
            cells += [None, None] if c == "　" else [BLANK + 1 + 2 * letters.index(c)]
        for x, tile in enumerate(cells):
            for half in (0, 1):
                at = 0xC000 + 2 * (64 * (ROW + half) + COLUMN + x)
                struct.pack_into(">H", vram, at, BLANK if tile is None else tile + half)
        struct.pack_into(">H", vram, 0xF400, self.hscroll & 0x3FF)
        cram = bytearray(0x80)
        struct.pack_into(">H", cram, 2 * 1, self.ink)
        struct.pack_into(">H", cram, 2 * 13, self.back)
        vsram = bytearray(0x50)
        struct.pack_into(">H", vsram, 0, self.vscroll & 0x3FF)
        regions = {"vram": bytes(vram)}
        if self.regions:
            regions.update(vdp=bytes(self.registers), cram=bytes(cram), vsram=bytes(vsram))
        return regions


def header(address, size):
    data = b"GM G-5512   00\x53\x75"
    at = address - 0x01000180
    return data[at:at + size] if 0 <= at < len(data) else b""


class Run:
    def __init__(self, game: Game, size=(256, 224)):
        self.game, self.frame, self.events = game, 0, []
        glyphs = "# widths 7\n" + "".join(f"{text_hash(picture(c)).upper()}={c}\n" for c in set(LINE) - {"　"})
        self.reader = rd.Reader(header, platform="md", game_id="G-5512", data={"glyphs": glyphs.encode()},
                                regions=game.memory())
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.regions = self.game.memory()
            self.reader.frame(self.frame)
            self.events += [(self.frame, kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for _, kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for _, kind, e in self.events if kind == "layout"]


def boxes(dx=0, dy=0):
    x, y = 8 * COLUMN + dx, 8 * ROW + dy
    return [[x, y, 7, 16], [x + 7, y, 17, 16], [x + 24, y, 7, 16]]


def standing(game=None, **run):
    game = game or Game()
    r = Run(game, **run)
    r.tick(60)
    return game, r


def test_the_window_is_laid_out_where_plane_a_shows_it():
    _, run = standing()
    assert run.said() == [LINE]
    assert all(e.get("window") == "message" for _, kind, e in run.events if kind == "text")
    (lay,) = run.layouts()
    assert lay["glyphs"] == boxes() and lay["space"] == [256, 224] and lay["box"] == [24, 160, 31, 16]


def test_the_scroll_moves_it():
    game = Game()
    game.hscroll, game.vscroll = 16, 8
    _, run = standing(game)
    assert run.layouts()[0]["glyphs"] == boxes(16, -8)


def test_a_fade_closes_it_and_it_comes_back():
    game, run = standing()
    game.ink = 0x0888                        # the colours turning down
    run.tick(2)
    assert run.layouts()[1:] == [None]
    game.ink = 0x0000                        # all black: the ink is the window's colour
    run.tick(40)
    assert run.layouts()[1:] == [None]
    game.ink = 0x0EEE
    run.tick(40)
    assert run.layouts()[2]["glyphs"] == boxes() and run.said() == [LINE]


@pytest.mark.parametrize("register, value", [(1, 0x24), (11, 0x03), (11, 0x04)])   # screen off, scrolled by line
def test_no_layout_where_it_cant_be_placed(register, value):
    game = Game()
    game.registers[register] = value
    _, run = standing(game)
    assert run.said() == [LINE] and run.layouts() == []


def test_no_layout_without_the_vdps_regions_or_at_another_size():
    game = Game()
    game.regions = False
    _, run = standing(game)
    assert run.said() == [LINE] and run.layouts() == []
    _, run = standing(size=(320, 224))
    assert run.said() == [LINE] and run.layouts() == []


def test_a_wide_screen_is_320_across():
    game = Game()
    game.registers[12] = 0x81
    _, run = standing(game, size=(320, 224))
    assert run.layouts()[0]["space"] == [320, 224]
