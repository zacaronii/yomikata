"""Fire Emblem: Seima no Kouseki's layout (games/gba/AGB-BE8J.lua), Fuuin no Tsurugi's way: each row drawn whole in
the talk font, a character at the row's start plus the font's widths of those before (the full-width space steps
6), 16 high. A bubble's or the talk window's row is where one of its two runs of tiles (128, 188) is in BG0's map,
the narration's in one of the two rows of a 64-by-32 sprite from tile 512 (the pen 4 in); which one is read off the
tiles, the run or row
holding the row's first inked characters, a count of rows only where both do. Laid out while the page is waited on
and has stood; closed when it moves on, a row is wiped, or the layer fades; no layout for a page with an empty row
between rows, without the I/O registers, or on another picture size.
Invented characters, font and pictures."""
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/gba/AGB-BE8J.lua"

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

FONT = 0x08593E74
A, I, U, SP = b"\x82\xa0", b"\x82\xa2", b"\x82\xa4", b"\x81\x40"     # あ, い, う and the full-width space
WIDTHS = {A: 11, I: 9, U: 10, SP: 7}
INKED = {A: 0, I: 3, U: 6, SP: None}      # the one column each character's ink is in (the space has none)
BUFFER = 0x0202A600                     # the first copy
ROW, WAIT, BUBBLE, FACE = b"\x01", b"\x03", b"\x02", b"\x10\x05\x06"


def font_chunk() -> bytes:
    """A table of words by second byte, each pointing at one record: a column of ink, all 16 rows."""
    out = bytearray(4 * 256)
    records = bytearray()
    at = FONT + len(out)
    for pair, width in WIDTHS.items():
        column = INKED[pair]
        rows = b"".join(struct.pack("<I", 0 if column is None else 3 << (2 * column)) for _ in range(16))
        out[4 * pair[1]:4 * pair[1] + 4] = struct.pack("<I", at + len(records))
        records += struct.pack("<IBBH", 0, pair[0], width, 0) + rows
    return bytes(out + records)


class Game:
    def __init__(self, message: bytes):
        self.message = message
        self.display, self.blend, self.amount, self.io = 0x1F40, 0, 0, True
        self.strips = {}            # tile: (column, row) in BG0's map
        self.narration = None       # (x, y) of the 64-by-32 sprite from tile 865
        self.drawn = {}             # ("bg", tile) or ("narration", row): the characters drawn there, in order
        self.at_offset = 0
        self.wiped = False
        self.procs, self.moved = False, 0

    def memory(self):
        ram = bytearray(0x40000)
        start = BUFFER - 0x02000000
        ram[start:start + len(self.message)] = self.message
        iwram = bytearray(0x8000)
        iwram[0x6470:0x6480] = bytes.fromhex("21460d0891460d08b1460d08cd460d08")
        wait = BUFFER + len(self.message) - 1 + self.at_offset
        if self.procs:              # a window's word, kept in work RAM among the game's processes, into the third copy
            third = 0x800 + BUFFER - 0x02000000
            ram[third:third + len(self.message)] = self.message
            struct.pack_into("<I", ram, 0x24E00 + 0x40, wait + 0x800 + self.moved)
        else:
            iwram[0x40:0x44] = struct.pack("<I", wait)
        vram = bytearray(0x18000)
        for (kind, key), characters in self.drawn.items():
            pen = 4 if kind == "narration" else 0
            for pair in characters:
                column = INKED[pair]
                if column is not None and not self.wiped:
                    c = pen + column
                    for r in range(16):
                        if kind == "bg":
                            tile = key + 2 * (c // 8) + (1 if r >= 8 else 0)
                        else:
                            tile = 0x800 + 512 + 64 * key + c // 8 + (32 if r >= 8 else 0)
                        vram[32 * tile + 4 * (r % 8) + (c % 8) // 2] |= 1 << (4 * (c % 2))
                pen += 6 if pair == SP else WIDTHS[pair]
        for tile, (x, y) in self.strips.items():
            for k in range(3):
                struct.pack_into("<H", vram, 0x6000 + 2 * (32 * y + x + k), tile + 2 * k | (2 << 12))
                struct.pack_into("<H", vram, 0x6000 + 2 * (32 * (y + 1) + x + k), tile + 2 * k + 1 | (2 << 12))
        oam = bytearray(b"".join(struct.pack("<HHHH", 0x200, 0, 0, 0) for _ in range(128)))
        if self.narration:
            x, y = self.narration
            oam[0:8] = struct.pack("<HHHH", y | (1 << 14), x | (3 << 14), 512 | (2 << 12), 0)
        io = bytearray(0x400)
        io[0:2] = self.display.to_bytes(2, "little")
        io[8:10] = (0x0C00).to_bytes(2, "little")
        io[0x50:0x52] = self.blend.to_bytes(2, "little")
        io[0x54] = self.amount
        chunks = {0x02000000: bytes(ram), 0x03000000: bytes(iwram), 0x06000000: bytes(vram),
                  0x07000000: bytes(oam), 0x080000A0: b"FIREEMBLEM8\0BE8J", FONT: font_chunk()}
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
        self.reader = rd.Reader(game.memory(), platform="gba", game_id="AGB-BE8J", data={})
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


def bubble(message=FACE + ROW + A + I + ROW + I + A + WAIT, first=(A, I), second=(I, A)):
    game = Game(b"\0" + message)
    game.strips = {128: (8, 4), 188: (8, 6)}
    game.drawn = {("bg", 128): list(first), ("bg", 188): list(second)}
    return game


def test_a_bubbles_rows_are_where_their_tiles_are_in_the_map():
    run = Run(bubble())
    run.tick(10)
    assert run.said() == ["あい\nいあ"]
    assert all(e.get("window") == "message" for _, kind, e in run.events if kind == "text")
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[64, 32, 11, 16], [75, 32, 9, 16], None, [64, 48, 9, 16], [73, 48, 11, 16]]
    assert lay["box"] == [64, 32, 20, 32] and lay["space"] == [240, 160]


def test_a_row_goes_where_its_characters_are_drawn_not_where_a_count_puts_it():
    """A face loaded between two rows of one bubble: a count would start afresh and put the second row in 128
    again, but the game drew it in 188."""
    message = FACE + ROW + A + ROW + FACE + I + U + WAIT
    run = Run(bubble(message, first=(A,), second=(I, U)))
    run.tick(10)
    assert run.layouts()[-1]["glyphs"] == [[64, 32, 11, 16], None, [64, 48, 9, 16], [73, 48, 10, 16]]


def test_rows_alike_in_their_first_characters_are_told_apart_by_the_next():
    message = FACE + ROW + A + I + A + ROW + A + I + U + WAIT
    run = Run(bubble(message, first=(A, I, U), second=(A, I, A)))
    run.tick(10)
    assert [c[1] for c in run.layouts()[-1]["glyphs"] if c] == [48, 48, 48, 32, 32, 32]


def test_the_narrations_rows_are_its_sprites_rows_four_dots_in():
    """A page of one row drawn in the narration's second row (the page before it is passed over)."""
    game = Game(b"\0" + A + ROW + I + WAIT + ROW + I + SP + A + WAIT)
    game.narration = (8, 119)
    game.drawn = {("narration", 0): [A], ("narration", 1): [I, SP, A]}
    run = Run(game)
    run.tick(10)
    assert run.said() == ["い　あ"]
    assert run.layouts()[-1]["glyphs"] == [[12, 135, 9, 16], [21, 135, 6, 16], [27, 135, 11, 16]]


def test_no_layout_where_a_row_isnt_drawn_or_a_row_between_is_empty():
    run = Run(bubble(second=(A, A)))
    run.tick(10)
    assert run.said() == ["あい\nいあ"] and run.layouts() == []
    run = Run(bubble(FACE + ROW + A + ROW + ROW + I + WAIT, first=(A,), second=(I,)))
    run.tick(10)
    assert run.said() == ["あ\n\nい"] and run.layouts() == []


def test_moving_on_a_wipe_and_a_fade_close_the_layout():
    for change in ("at_offset", "wiped", "blend"):
        game = bubble()
        run = Run(game)
        run.tick(10)
        if change == "at_offset":
            game.at_offset = -2
        elif change == "wiped":
            game.wiped = True
        else:
            game.blend, game.amount = 0x81, 8
        run.tick(2)
        assert run.layouts()[1:] == [None], change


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


def test_a_windows_page_is_said_from_its_word_in_work_ram_and_laid_out_where_drawn():
    """The talk window along the screen's foot: its page typed by a word among the game's processes, into the third
    copy; its rows a run of BG0's tiles like a bubble's."""
    game = bubble()
    game.procs = True
    game.strips = {128: (10, 15), 188: (10, 17)}
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あい\nいあ"]
    assert run.layouts()[-1]["glyphs"] == [[80, 120, 11, 16], [91, 120, 9, 16], None, [80, 136, 9, 16],
                                           [89, 136, 11, 16]]
