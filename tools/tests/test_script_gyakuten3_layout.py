"""Gyakuten Saiban 3's layout (games/gba/AGB-A3JJ.lua), the first game's: each character of a page, a space too,
is a 16-by-16 sprite of its own, sprite 2 + 16 x row + column, drawn in its columns 1-13 and rows 3-15. The page is
laid out while the script stands on its wait or a choice (its answers said, not laid out); closed when it moves
on, the sprites change, the screen fades or shows no sprites, and where the host gives no I/O registers.
Invented characters and pictures."""
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/gba/AGB-A3JJ.lua"

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

TABLE = "# made up\nC000=あ\nC100=い\n7F01=　\n".encode()
W = lambda *words: struct.pack(f"<{len(words)}H", *words)
SPACE, A, I, ROW, WAIT, AUTO, CHOICE, CHOICE_END = 0x17F, 0xC0, 0xC1, 0x01, 0x02, 0x2E, 0x07, 0x08
BASE = 0x02010000
# A blank, あ, い; a new row; あ, a blank, い; the wait. Said without the blank it begins with.
PAGE_WORDS = (SPACE, A, I, ROW, A, SPACE, I, WAIT)
PAGE = "あい\nあ　い"
INKED, BLANK_TILE = 4, 8
SLOTS = {(0, 0): False, (0, 1): True, (0, 2): True, (1, 0): True, (1, 1): False, (1, 2): True}
BOXES = [[24, 119, 13, 13], [38, 119, 13, 13], False, [10, 137, 13, 13], [24, 137, 13, 13], [38, 137, 13, 13]]


class Game:
    def __init__(self, words=PAGE_WORDS, io: bool = True):
        self.script = W(*words)
        self.at = BASE + 2 * (len(words) - 1)          # standing on the page's last word
        self.slots = dict(SLOTS)                       # (row, column): inked
        self.display, self.blend, self.amount, self.io = 0x1F40, 0, 0, io
        self.top = 116                                 # the first row's sprites' y

    def memory(self):
        table = bytearray(0x400)
        for i in range(128):
            table[8 * i:8 * i + 2] = (0x0200).to_bytes(2, "little")           # not drawn
        for (row, column), inked in self.slots.items():
            i = 2 + 16 * row + column
            a0, a1 = self.top + 18 * row, (9 + 14 * column) | (1 << 14)
            a2 = (INKED if inked else BLANK_TILE) | (1 << 10)
            table[8 * i:8 * i + 6] = b"".join(v.to_bytes(2, "little") for v in (a0, a1, a2))
        tiles = bytearray(0x400)
        tiles[32 * INKED:32 * INKED + 128] = bytes((k * 7 + 1) & 0xFF or 1 for k in range(128))
        registers = bytearray(0x400)
        registers[0:2] = self.display.to_bytes(2, "little")
        registers[0x50:0x52] = self.blend.to_bytes(2, "little")
        registers[0x54] = self.amount
        chunks = {BASE: self.script + bytes(0x110), 0x03007200: struct.pack("<II", self.at, BASE),
                  0x03005610: bytes.fromhex("fd8203086d8303088d830308a9830308"), 0x080000A0: b"GYAKUTEN_SA3A3JJ",
                  0x07000000: bytes(table), 0x06010000: bytes(tiles)}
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
        self.reader = rd.Reader(game.memory(), platform="gba", game_id="AGB-A3JJ", data={"tbl": TABLE})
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


def standing(game: Game = None, **run):
    game = game or Game()
    r = Run(game, **run)
    r.tick(30)
    return game, r


def test_a_page_on_its_wait_is_laid_out_from_its_sprites():
    """Each character's box is its sprite's drawn cell, the blank the page begins with passed over, a space's
    sprite its box too, a row's end none; said in the message window, laid out after its sprites stand."""
    _, run = standing()
    assert run.said() == [PAGE]
    assert all(e.get("window") == "message" for _, kind, e in run.events if kind == "text")
    (lay,) = run.layouts()
    assert lay["glyphs"] == [b if b else None for b in BOXES]
    assert lay["box"] == [10, 119, 41, 31] and lay["space"] == [240, 160]
    frame = next(f for f, kind, _ in run.events if kind == "layout")
    assert frame > next(f for f, kind, _ in run.events if kind == "text") + 15      # once its sprites have stood


def test_moving_on_closes_the_layout():
    game, run = standing()
    game.at -= 2                                         # the script goes on past the wait (here, back a word)
    run.tick(3)
    assert run.layouts()[1:] == [None]


def test_a_fade_closes_the_layout_and_it_comes_back_after():
    game, run = standing()
    game.blend, game.amount = 0xD0, 8                    # darkening, the sprites a first target
    run.tick(3)
    assert run.layouts()[1:] == [None]
    game.blend, game.amount = 0, 0
    run.tick(30)
    assert run.layouts()[2]["glyphs"] == [b if b else None for b in BOXES] and run.said() == [PAGE]


def test_sprites_not_drawn_close_the_layout():
    game, run = standing()
    game.display = 0x0F40                                # sprites off
    run.tick(3)
    assert run.layouts()[1:] == [None]


@pytest.mark.parametrize("change", ["blank where a character is", "inked where a space is", "a sprite gone"])
def test_sprites_that_are_not_the_pages_get_no_layout(change):
    game = Game()
    if change == "blank where a character is":
        game.slots[(1, 2)] = False
    elif change == "inked where a space is":
        game.slots[(1, 1)] = True
    else:
        del game.slots[(0, 2)]
    _, run = standing(game)
    assert run.said() == [PAGE] and run.layouts() == []


def test_a_page_that_goes_on_by_itself_gets_no_layout():
    game = Game((SPACE, A, I, ROW, A, SPACE, I, AUTO, A, A))
    game.at = BASE + 2 * 8                               # just past the page, the next one begun
    _, run = standing(game)
    assert run.said() == [PAGE] and run.layouts() == []


def test_no_io_registers_or_another_picture_size_no_layout():
    _, run = standing(Game(io=False))
    assert run.said() == [PAGE] and run.layouts() == []
    _, run = standing(size=(256, 224))
    assert run.said() == [PAGE] and run.layouts() == []


def test_a_page_before_a_choice_is_laid_out_and_its_answers_are_not():
    game = Game((SPACE, A, I, ROW, A, SPACE, I, CHOICE, I, ROW, A, CHOICE_END, 0, 0))
    game.at = BASE + 2 * 7                               # standing on the choice
    _, run = standing(game)
    assert run.said() == [PAGE, "い\nあ"]
    (lay,) = run.layouts()
    assert lay["glyphs"] == [b if b else None for b in BOXES]
    assert [e.get("window") for _, kind, e in run.events if kind == "text"] == ["message", None]


def test_while_a_choices_answers_are_up_the_page_is_laid_out_where_it_is_drawn_again():
    game = Game((SPACE, A, I, ROW, A, SPACE, I, CHOICE, I, ROW, A, CHOICE_END, 0, 0))
    game.at = BASE + 2 * 7
    _, run = standing(game)
    game.at, game.top = BASE + 2 * 11, 20                # on the choice's end, the page drawn again higher up
    run.tick(30)
    lays = run.layouts()
    assert lays[1] is None and lays[2]["glyphs"][0] == [24, 23, 13, 13]
    assert run.said() == [PAGE, "い\nあ"]
    game.at = BASE + 2 * 14                              # past the choice: closed
    run.tick(3)
    assert run.layouts()[-1] is None


def test_a_row_end_before_a_pages_first_character_starts_no_row():
    """The script can hold a row's end ahead of a page's characters (here after a choice's word): the game draws the
    page from its first row all the same, so the boxes are where they are without it."""
    game = Game((CHOICE, ROW, SPACE, A, I, ROW, A, SPACE, I, WAIT))
    game.at = BASE + 2 * 9
    _, run = standing(game)
    assert run.said()[-1] == PAGE
    (lay,) = run.layouts()
    assert lay["glyphs"] == [b if b else None for b in BOXES]
