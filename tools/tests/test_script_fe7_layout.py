"""Fire Emblem: Rekka no Ken's layout (games/gba/AGB-AE7J.lua): each row drawn whole in the talk font, a character
at the row's start plus the font's widths of those before (the full-width space steps 6), 16 high. A bubble's row
is where its run of tiles (128 or 188, in turn from a bubble's start) is in BG0's map; the talk window's and the
map's windows' rows are sprites from tile 128 or 384, 64 a row; the speaker's name is on the tab's sprites (tile
960), from its first inked column. Laid out while the page is waited on and has stood, each row's first character
seen drawn in its tiles; closed when it moves on, a row isn't found or is wiped, or the layer fades; no layout for
a page with an empty row between rows, without the I/O registers, or on another picture size.
Invented characters, font and pictures."""
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/gba/AGB-AE7J.lua"

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

FONT, NAME_FONT = 0x08BDC0E0, 0x08BC1FEC
A, I, SP = b"\x82\xa0", b"\x82\xa2", b"\x81\x40"          # あ, い and the full-width space
WIDTHS = {A: 11, I: 9, SP: 7}
NAME_WIDTHS = {A: 8, I: 7}
NAME_BLANK = 2                                             # the name font's あ has two blank columns
COPIES, THIRD = 0x0202A5B0, 0x0202A5B0 + 0x800
ROW, WAIT, BUBBLE, FACE = b"\x01", b"\x03", b"\x02", b"\x10\x05\x06"
TAB_INK = 17                                               # the tab's first inked column


def font_chunk(table: int, first: int, widths: dict, blank: int = 0) -> bytes:
    """A table of words by second byte (from `first`), each pointing at one record."""
    out = bytearray(4 * 256)
    records = bytearray()
    at = table + len(out)
    for pair, width in widths.items():
        rows = b"".join(struct.pack("<I", 3 << (2 * blank)) for _ in range(16))
        record = struct.pack("<IBBH", 0, pair[0], width, 0) + rows
        out[4 * (pair[1] - first):4 * (pair[1] - first) + 4] = struct.pack("<I", at + len(records))
        records += record
    return bytes(out + records)


def sprite(x: int, y: int, tile: int, palette: int, wide: bool = True) -> bytes:
    a0 = y | (1 << 14) if wide else y
    a1 = x | (2 << 14) if wide else x
    return struct.pack("<HHHH", a0, a1, tile | (palette << 12), 0)


class Game:
    def __init__(self, message: bytes, third: bool = False, name: bytes = b""):
        self.message, self.third, self.name = message, third, name
        self.display, self.blend, self.amount, self.io = 0x1F40, 0, 0, True
        self.strips = {}            # tile: (column, row) in BG0's map
        self.sprites = []           # (x, y, tile, palette)
        self.tab = None             # (x, y): the tab's two sprites
        self.at_offset = 0
        self.wiped = False          # the rows' tiles blank (a window cleared for the next page)

    def memory(self):
        ram = bytearray(0x40000)
        start = (THIRD if self.third else COPIES) - 0x02000000
        ram[start:start + len(self.message)] = self.message
        ram[0x2BC14:0x2BC14 + len(self.name)] = self.name
        wait = start + len(self.message) - 1 + 0x02000000 + self.at_offset
        iwram = bytearray(0x8000)
        iwram[0x5A70:0x5A80] = bytes.fromhex("05e80b0875e80b0895e80b08b1e80b08")
        if self.third:
            ram[0x24E00 + 0x40:0x24E00 + 0x44] = struct.pack("<I", wait)
        else:
            iwram[0x40:0x44] = struct.pack("<I", wait)
        vram = bytearray(0x18000)

        def ink(address):                                    # the invented font's one column of ink, a tile's
            for r in range(8):
                vram[address + 4 * r] = 0 if self.wiped else 1
        for tile in self.strips:
            ink(32 * tile)
            ink(32 * (tile + 1))
        for _, _, tile, palette in self.sprites:
            if palette == 5:
                ink(0x10000 + 32 * tile)
                ink(0x10000 + 32 * (tile + 32))
        for tile, (x, y) in self.strips.items():
            for k in range(3):
                struct.pack_into("<H", vram, 0x6000 + 2 * (32 * y + x + k), tile + 2 * k | (2 << 12))
                struct.pack_into("<H", vram, 0x6000 + 2 * (32 * (y + 1) + x + k), tile + 2 * k + 1 | (2 << 12))
        oam = bytearray(b"".join(struct.pack("<HHHH", 0x200, 0, 0, 0) for _ in range(128)))
        listed = list(self.sprites)
        if self.tab:
            listed += [(self.tab[0], self.tab[1], 960, 2), (self.tab[0] + 32, self.tab[1], 964, 2)]
            column = TAB_INK                                 # a dot of ink in the tab's tiles, at that column
            tile = 960 + column // 8
            vram[0x10000 + tile * 32 + 4 * 3 + (column % 8) // 2] = 1 << (4 * (column % 2))
        for i, (x, y, tile, palette) in enumerate(listed):
            oam[8 * i:8 * i + 8] = sprite(x, y, tile, palette)
        io = bytearray(0x400)
        io[0:2] = self.display.to_bytes(2, "little")
        io[8:10] = (0x0C00).to_bytes(2, "little")
        io[0x50:0x52] = self.blend.to_bytes(2, "little")
        io[0x54] = self.amount
        chunks = {0x02000000: bytes(ram), 0x03000000: bytes(iwram), 0x06000000: bytes(vram),
                  0x07000000: bytes(oam), 0x080000A0: b"FIREEMBLEM7\0AE7J",
                  FONT: font_chunk(FONT, 0, WIDTHS),
                  NAME_FONT: font_chunk(NAME_FONT, 0x40, NAME_WIDTHS, NAME_BLANK)}
        if self.io:
            chunks[0x04000000] = bytes(io)

        def read(address: int, size: int) -> bytes:
            for start_, data in chunks.items():
                if start_ <= address < start_ + len(data):
                    return data[address - start_:address - start_ + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(240, 160)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="gba", game_id="AGB-AE7J", data={})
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


def bubble(message=FACE + ROW + A + I + ROW + I + A + WAIT, strips=None):
    game = Game(b"\0" + message)
    game.strips = strips if strips is not None else {128: (8, 4), 188: (8, 6)}
    return game


def test_a_bubbles_rows_are_where_their_tiles_are_in_the_map():
    run = Run(bubble())
    run.tick(10)
    assert run.said() == ["あい\nいあ"]
    assert all(e.get("window") == "message" for _, kind, e in run.events if kind == "text")
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[64, 32, 11, 16], [75, 32, 9, 16], None, [64, 48, 9, 16], [73, 48, 11, 16]]
    assert lay["box"] == [64, 32, 20, 32] and lay["space"] == [240, 160]


def test_a_bubbles_rows_take_its_tiles_in_turn_and_start_afresh_on_a_new_bubble():
    """The page's one row is the bubble's third: tile 128 again; after a 0x02, its first: 128 too; after a
    page of one row with none before it in the bubble, the next page's row is the second: 188."""
    third = FACE + ROW + A + ROW + I + WAIT + ROW + A + WAIT
    run = Run(bubble(third, {128: (2, 10), 188: (8, 6)}))
    run.tick(10)
    assert run.layouts()[-1]["glyphs"] == [[16, 80, 11, 16]]
    second = FACE + ROW + A + WAIT + ROW + I + WAIT
    run = Run(bubble(second, {128: (2, 10), 188: (8, 6)}))
    run.tick(10)
    assert run.layouts()[-1]["glyphs"] == [[64, 48, 9, 16]]
    afresh = FACE + ROW + A + WAIT + BUBBLE + ROW + I + WAIT
    run = Run(bubble(afresh, {128: (2, 10), 188: (8, 6)}))
    run.tick(10)
    assert run.layouts()[-1]["glyphs"] == [[16, 80, 9, 16]]


def test_the_full_width_space_steps_six():
    run = Run(bubble(FACE + ROW + A + SP + I + WAIT))
    run.tick(10)
    assert run.said() == ["あ　い"]
    assert run.layouts()[-1]["glyphs"] == [[64, 32, 11, 16], [75, 32, 6, 16], [81, 32, 9, 16]]


def test_the_tacticians_name_is_laid_out_in_its_place():
    game = bubble(FACE + ROW + A + b"\x80\x20" + I + WAIT)
    game.name = I + A
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あいあい"]
    assert [c[0] for c in run.layouts()[-1]["glyphs"]] == [64, 75, 84, 95]


def test_a_windows_rows_are_its_sprites_from_tile_384():
    game = Game(b"\0" + A + I + ROW + I + WAIT, third=True)
    game.sprites = [(52, 40, 384, 5), (84, 40, 388, 5), (52, 56, 448, 5)]
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あい\nい"]
    assert run.layouts()[-1]["glyphs"] == [[52, 40, 11, 16], [63, 40, 9, 16], None, [52, 56, 9, 16]]


def test_the_talk_window_and_the_speakers_name_on_its_tab():
    game = Game(b"\0" + b"\x80\x23" + A + I + ROW + A + ROW + I + WAIT)
    game.sprites = [(40, 112, 128, 5), (40, 128, 192, 5)]
    game.tab = (32, 92)
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あい\nあ\nい"]
    x = 32 + TAB_INK - NAME_BLANK
    assert run.layouts()[-1]["glyphs"] == [[x, 92, 8, 16], [x + 8, 92, 7, 16], None, [40, 112, 11, 16], None,
                                           [40, 128, 9, 16]]


def test_no_layout_where_a_row_isnt_found_or_a_row_between_is_empty():
    run = Run(bubble(strips={128: (8, 4)}))
    run.tick(10)
    assert run.said() == ["あい\nいあ"] and run.layouts() == []
    run = Run(bubble(FACE + ROW + A + ROW + ROW + I + WAIT))
    run.tick(10)
    assert run.said() == ["あ\n\nい"] and run.layouts() == []


def test_moving_on_closes_and_a_fade_closes():
    game = bubble()
    run = Run(game)
    run.tick(10)
    game.at_offset = -2                                     # typing on: no longer on the wait
    run.tick(2)
    assert run.layouts()[1:] == [None]
    game = bubble()
    run = Run(game)
    run.tick(10)
    game.blend, game.amount = 0x81, 8                       # BG0 darkened
    run.tick(2)
    assert run.layouts()[1:] == [None]


def test_wiped_rows_close_the_layout():
    """After the button the window is cleared before the word leaves the wait: the rows' first characters are no
    longer drawn in their tiles, so the layout closes; a page whose rows aren't drawn yet isn't laid out."""
    game = bubble()
    run = Run(game)
    run.tick(10)
    game.wiped = True
    run.tick(2)
    assert run.layouts()[1:] == [None]
    game = Game(b"\0" + A + I + ROW + I + WAIT, third=True)
    game.sprites = [(52, 40, 384, 5), (52, 56, 448, 5)]
    game.wiped = True
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あい\nい"] and run.layouts() == []


def test_no_layout_without_the_registers_or_on_another_size():
    game = bubble()
    game.io = False
    run = Run(game)
    run.tick(10)
    assert run.said() and run.layouts() == []
    run = Run(bubble(), size=(480, 320))
    run.tick(10)
    assert run.said() and run.layouts() == []


def test_laid_out_once_the_rows_have_stood():
    run = Run(bubble())
    run.tick(10)
    said = next(f for f, kind, _ in run.events if kind == "text")
    laid = next(f for f, kind, _ in run.events if kind == "layout")
    assert laid >= said + 3
