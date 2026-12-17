"""Ougon no Taiyou's layout (games/gba/AGB-AGSJ.lua): each character is a 16-by-16 sprite of its own, placed on the
screen by the sprite table; its box is the font's drawn cell: from the sprite's x + 1, 10 across (cut where the
next character's begins sooner) and 12 rows down.
Closed when the sprites change or go, while the screen fades (BLDCNT, BLDY) or doesn't draw sprites (DISPCNT),
and where the host gives no I/O registers. Invented characters and pictures."""

import os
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
SCRIPT = ROOT / "games/gba/AGB-AGSJ.lua"
HEADER = b"OugonTaiyo_AAGSJ"
CODE = b"\x01\x33\xA0\xE3\x00\x22\xB3\xE5\xB8\x10\xD3\xE1\x00\x00\x4F\xE1"
CHARACTERS = "あいうかきさしだ"
MARKED = "だ"


def cell(k: int) -> bytes:
    """An invented character's four tiles (4 bits a pixel, the left pixel of a byte in its low bits): ink of its own
    in columns 1 to 9 and rows 0 to 11, and for a voiced one (MARKED) a mark reaching column 11."""
    pixels = {(1 + (k * 3 + n) % 9, (k + 5 * n) % 12) for n in range(12)}
    if CHARACTERS[k] in MARKED:
        pixels |= {(10, 1), (11, 1), (11, 0)}
    out = bytearray(128)
    for x, y in pixels:
        at = ((y // 8) * 2 + x // 8) * 32 + (y % 8) * 4 + (x % 8) // 2
        out[at] |= 0xF << (4 * (x % 2))
    return bytes(out)


def picture(tiles: bytes) -> bytes:
    """The script's picture of a sprite: 16 rows of 16 pixels, the leftmost in a byte's high bits."""
    out = bytearray()
    for y in range(16):
        for half in range(2):
            at = ((y // 8) * 2 + half) * 32 + (y % 8) * 4
            out += bytes(((b & 0x0F) << 4) | (b >> 4) for b in tiles[at:at + 4])
    return bytes(out)


GLYPHS = "".join(f"{text_hash(picture(cell(k)))}={ch}\n" for k, ch in enumerate(CHARACTERS)).encode()


class Game:
    """The sprite table, the sprites' tiles (each character's at 4 * (its number + 1)), the I/O registers."""

    def __init__(self, io: bool = True):
        self.sprites = []                                   # (x, y, character, affine)
        self.display, self.blend, self.amount, self.io = 0x1F40, 0, 0, io
        self.tiles = bytearray(0x8000)
        for k in range(len(CHARACTERS)):
            self.tiles[32 * 4 * (k + 1):32 * 4 * (k + 2)] = cell(k)

    def page(self, *rows):
        """Rows of (x, character) at the rows' ys."""
        self.sprites = [(x, y, ch, False) for y, row in rows for x, ch in row]

    def memory(self):
        table = bytearray(0x400)
        for i in range(128):
            table[8 * i:8 * i + 2] = (0x0200).to_bytes(2, "little")           # not drawn
        for i, (x, y, ch, affine) in enumerate(self.sprites):
            a0 = y | (0x100 if affine else 0)
            a1 = (x & 0x1FF) | (1 << 14)
            a2 = 4 * (CHARACTERS.index(ch) + 1)
            table[8 * i:8 * i + 6] = b"".join(v.to_bytes(2, "little") for v in (a0, a1, a2))
        registers = bytearray(0x400)
        registers[0:2] = self.display.to_bytes(2, "little")
        registers[0x50:0x52] = self.blend.to_bytes(2, "little")
        registers[0x54] = self.amount
        chunks = {0x080000A0: HEADER, 0x03000000: CODE + bytes(16), 0x02000000: bytes(64), 0x07000000: bytes(table),
                  0x06010000: bytes(self.tiles)}
        if self.io:
            chunks[0x04000000] = bytes(registers)

        def read(address: int, size: int) -> bytes:
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(240, 160)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="gba", game_id="AGB-AGSJ", data={"glyphs": GLYPHS})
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


PAGE = "あいう　かき\nさし"
ROWS = ((109, ((30, "あ"), (40, "い"), (50, "う"), (67, "か"), (73, "き"))), (124, ((30, "さ"), (41, "し"))))
BOXES = [[31, 109, 10, 12], [41, 109, 10, 12], [51, 109, 10, 12], [61, 109, 7, 12], [68, 109, 6, 12],
         [74, 109, 10, 12], None, [31, 124, 10, 12], [42, 124, 10, 12]]


def standing(game: Game = None, **run):
    game = game or Game()
    game.page(*ROWS)
    r = Run(game, **run)
    r.tick(30)
    return game, r


def test_a_page_standing_is_boxed_by_its_sprites_and_the_fonts_drawn_cell():
    _, run = standing()
    assert run.said() == [PAGE]
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["space"] == [240, 160]
    assert lay["glyphs"] == BOXES and lay["box"] == [31, 109, 53, 27]


def test_a_fade_closes_the_layout_and_it_comes_back_after():
    game, run = standing()
    game.blend, game.amount = 0xD0, 8                 # the sprites darkened
    run.tick(3)
    assert run.layouts()[1:] == [None]
    game.blend, game.amount = 0x50, 8                 # blended with another layer, not faded: shown as they are
    run.tick(2)
    assert run.layouts()[2]["glyphs"] == BOXES
    game.blend, game.amount = 0x90, 4                 # brightened
    run.tick(2)
    assert run.layouts()[3] is None
    game.blend, game.amount = 0x90, 0
    run.tick(2)
    assert run.layouts()[4]["glyphs"] == BOXES and run.said() == [PAGE]


def test_sprites_not_drawn_close_the_layout():
    game, run = standing()
    game.display = 0x0F40                             # sprites off
    run.tick(2)
    game.display = 0x1FC0                             # blanked
    run.tick(2)
    assert run.layouts()[1:] == [None]


def test_the_next_page_typing_closes_and_is_laid_out_once_said():
    game, run = standing()
    game.page((109, ((30, "か"),)))
    run.tick(2)
    assert run.layouts()[1:] == [None]
    game.page((109, ((30, "か"), (41, "さ"))))
    run.tick(30)
    assert run.said() == [PAGE, "かさ"]
    assert run.layouts()[-1]["glyphs"] == [[31, 109, 10, 12], [42, 109, 10, 12]]


def test_the_sprites_going_close_the_layout():
    game, run = standing()
    game.sprites = []
    run.tick(2)
    assert run.layouts()[1:] == [None]


def test_a_voiced_kanas_box_takes_in_its_mark_and_is_cut_at_the_next():
    """A character whose picture has ink in columns 11 or 12 (a voiced kana's mark) is boxed 12 across, cut where the
    next character's box begins; a space after it begins past its mark."""
    game = Game()
    game.page((109, ((30, "だ"), (40, "い"), (50, "だ"), (70, "う"))))
    run = Run(game)
    run.tick(30)
    assert run.said() == ["だいだ　う"]
    assert run.layouts()[0]["glyphs"] == [[31, 109, 10, 12], [41, 109, 10, 12], [51, 109, 12, 12],
                                          [63, 109, 8, 12], [71, 109, 10, 12]]


def test_an_affine_sprite_gets_no_box():
    game = Game()
    game.page(*ROWS)
    game.sprites[1] = game.sprites[1][:3] + (True,)
    run = Run(game)
    run.tick(30)
    assert run.said() == [PAGE]
    assert run.layouts()[0]["glyphs"] == BOXES[:1] + [None] + BOXES[2:]


def test_no_registers_or_another_picture_size_get_no_layout():
    _, run = standing(Game(io=False))
    assert run.said() == [PAGE] and run.layouts() == []
    _, run = standing(size=(256, 224))
    assert run.said() == [PAGE] and run.layouts() == []
