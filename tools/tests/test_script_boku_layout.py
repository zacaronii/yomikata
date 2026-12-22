"""Boku no Natsuyasumi's layout (games/ps1/SCPS-10088.lua): the page is drawn from a record beside its pointer,
where its first character goes and whether it is written downwards. Written downwards, characters are 13 dots apart
down a line and lines 14 dots apart leftwards; written across, 14 apart across and lines 13 apart down. A box is
the pen's cell, 14 wide and 13 high. Laid out 4 frames after the game's routine has walked the page (the word
beside the record set just past its end), when the picture shows it. Invented text."""

import os
import struct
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
SCRIPT = ROOT / "games/ps1/SCPS-10088.lua"
TABLE = (ROOT / "tables/ps1/SCPS-10088.tbl").read_bytes()
PAGE_AT = 0x100000                        # where the invented page is in RAM
CODES = {"　": 0x0000, "あ": 0x0073, "い": 0x0075, "か": 0x007C, "ん": 0x00C2}
NEW_LINE, END, PAGE_END, OTHER = 0x8001, 0x8000, 0x8002, 0x8005


class Game:
    def __init__(self):
        self.ram = bytearray(0x200000)
        for address, word in ((0x8001E6B8, 0x0C014DA1), (0x8003AF74, 0x0C005779), (0x8004E718, 0x0C0138C7)):
            struct.pack_into("<I", self.ram, address & 0x1FFFFF, word)

    def page(self, codes, x=297, y=22, downwards=True, walked=True):
        body = b"".join(struct.pack("<H", c) for c in codes)
        self.ram[PAGE_AT:PAGE_AT + len(body)] = body
        struct.pack_into("<I", self.ram, 0x359E4, 0x12 if downwards else 0x02)
        struct.pack_into("<hh", self.ram, 0x359E8, x, y)
        struct.pack_into("<I", self.ram, 0x359EC, 0x80000000 + PAGE_AT)
        end = next(i for i, c in enumerate(codes) if c in (END, PAGE_END))
        past = 2 * end + (4 if codes[end] == PAGE_END else 2)
        struct.pack_into("<I", self.ram, 0x359F0, 0x80000000 + PAGE_AT + (past if walked else 0))

    def walk(self):
        """The routine walks the page: the word beside the record goes just past its end."""
        codes = [struct.unpack_from("<H", self.ram, PAGE_AT + 2 * i)[0] for i in range(256)]
        end = next(i for i, c in enumerate(codes) if c in (END, PAGE_END))
        past = 2 * end + (4 if codes[end] == PAGE_END else 2)
        struct.pack_into("<I", self.ram, 0x359F0, 0x80000000 + PAGE_AT + past)

    def close(self):
        struct.pack_into("<I", self.ram, 0x359EC, 0)

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            a = address & 0x1FFFFFFF
            return ram[a:a + size] if a < len(ram) else b""
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240)):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SCPS-10088", data={"tbl": TABLE})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events if kind == "layout"]


def codes(text: str):
    out = []
    for ch in text:
        out.append(NEW_LINE if ch == "\n" else CODES[ch])
    return out


def test_a_page_written_downwards_is_boxed_down_its_lines_right_to_left():
    game = Game()
    game.page(codes("あい\nか") + [END])
    run = Run(game)
    run.tick(6)
    assert run.said() == ["あい\nか"]
    (lay,) = run.layouts()
    assert lay["window"] == "panel" and lay["space"] == [320, 240]
    assert lay["glyphs"] == [[297, 22, 14, 13], [297, 35, 14, 13], None, [283, 22, 14, 13]]
    assert lay["box"] == [283, 22, 28, 26]


def test_the_wide_space_a_line_starts_with_has_no_box_as_it_is_dropped():
    game = Game()
    game.page(codes("あい\n　か\n\n") + [PAGE_END, 0x0018])
    run = Run(game)
    run.tick(6)
    assert run.said() == ["あい\nか"]
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[297, 22, 14, 13], [297, 35, 14, 13], None, [283, 35, 14, 13]]


def test_a_page_written_across_steps_right_and_its_lines_down():
    game = Game()
    game.page(codes("あい\nん") + [END], x=40, y=100, downwards=False)
    run = Run(game)
    run.tick(6)
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[40, 100, 14, 13], [54, 100, 14, 13], None, [40, 113, 14, 13]]


def test_a_code_the_game_passes_over_takes_no_place():
    game = Game()
    game.page([CODES["あ"], OTHER, CODES["い"], END])
    run = Run(game)
    run.tick(6)
    assert run.said() == ["あ\ufffdい"]
    (lay,) = run.layouts()
    assert lay["glyphs"] == [[297, 22, 14, 13], None, [297, 35, 14, 13]]


def test_the_layout_closes_when_the_page_goes_and_comes_back_with_the_next():
    game = Game()
    game.page(codes("あい") + [END])
    run = Run(game)
    run.tick(6)
    game.close()
    run.tick(6)
    assert run.layouts() == [run.layouts()[0], None]
    game.page(codes("かん") + [END], y=30)
    run.tick(6)
    assert run.said() == ["あい", "かん"]
    assert run.layouts()[-1]["glyphs"] == [[297, 30, 14, 13], [297, 43, 14, 13]]


def test_the_page_moving_closes_and_lays_it_out_again_where_it_now_starts():
    game = Game()
    game.page(codes("あい") + [END])
    run = Run(game)
    run.tick(6)
    game.page(codes("あい") + [END], x=250)
    run.tick(6)
    assert run.said() == ["あい"]
    assert run.layouts()[1] is None and run.layouts()[2]["glyphs"][0] == [250, 22, 14, 13]


def test_another_picture_size_gets_the_text_and_no_layout():
    game = Game()
    game.page(codes("あい") + [END])
    run = Run(game, size=(640, 480))
    run.tick(6)
    assert run.said() == ["あい"] and run.layouts() == []


def test_a_page_is_laid_out_four_frames_after_the_routine_has_walked_it():
    game = Game()
    game.page(codes("あい") + [END], walked=False)   # a new message: the word is still at the page's start
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あい"] and run.layouts() == []
    game.walk()
    run.tick(4)
    assert run.layouts() == []
    run.tick(1)
    assert run.layouts()[0]["glyphs"] == [[297, 22, 14, 13], [297, 35, 14, 13]]


def test_a_page_ended_by_a_page_break_counts_the_word_after_it():
    game = Game()
    game.page(codes("あ") + [PAGE_END, 0x0040])
    struct.pack_into("<I", game.ram, 0x359F0, 0x80000000 + PAGE_AT + 4)   # just past the 0x8002, not its word
    run = Run(game)
    run.tick(10)
    assert run.said() == ["あ"] and run.layouts() == []
    game.walk()
    run.tick(6)
    assert len(run.layouts()) == 1
