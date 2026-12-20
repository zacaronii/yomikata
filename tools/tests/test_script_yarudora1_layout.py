"""Yarudora Vol. 1's layout (games/ps1/SCPS-10053.lua, lib/yarudora_canvas.lua): the same canvas and sprite as
Vol. 2-4, the sprite listed for the video chip between 0x80079000 and 0x8007D000. A line runs on across its
strings, 12 dots a character, 21 to a row, the next row one character in. Laid out once each character's cell has
ink and has stood a few frames. Invented text."""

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
SCRIPT = ROOT / "games/ps1/SCPS-10053.lua"
BUILD = {0x80011EE0: 0x0C016C42, 0x80033708: 0x0C006201}
TOKEN, TYPING, SCENE, LIST = 0x8011EFE4, 0x801FFE00, 0x80199200, 0x80079CC4


def sprite(x: int, y: int) -> bytes:
    return struct.pack("<IIhhII", 0x04079E00, 0x65808080, x, y, 0x7FE6 << 16 | 80 << 8 | 64, 48 << 16 | 192)


class Game:
    def __init__(self, strings, x=26, y=182):
        self.strings, self.at = [s.encode("cp932") for s in strings], None
        self.vram = bytearray(1024 * 512 * 2)
        self.list = sprite(x, y)

    def ink(self, cells):
        for row, column in cells:
            cx, cy = 12 * column + 5, 16 * row + 5
            u, page = (64 + cx, 384) if cx < 192 else (cx - 192, 448)
            a = 2 * ((256 + 80 + cy) * 1024 + page + u // 4)
            struct.pack_into("<H", self.vram, a, struct.unpack_from("<H", self.vram, a)[0] | 1 << 4 * (u % 4))

    def clear(self):
        self.vram[:] = bytes(len(self.vram))

    def memory(self):
        pool, starts = b"", []
        for s in self.strings + [b"#"]:
            starts.append(SCENE + len(pool))
            pool += s + b"\0"
        at = starts[self.at] if self.at is not None else starts[-1]
        chunks = {a: struct.pack("<I", v) for a, v in BUILD.items()}
        chunks[SCENE] = pool + bytes(64)
        chunks[TOKEN] = struct.pack("<I", at)
        chunks[TYPING] = struct.pack("<I", at + 2 if self.at is not None else 0x8011EFF0)
        lists = bytearray(0x4000)
        lists[LIST - 0x80079000:LIST - 0x80079000 + len(self.list)] = self.list
        chunks[0x80079000] = bytes(lists)

        def read(address, size):
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240), video=True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SCPS-10053", regions=self.regions)
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(*size)

    def tick(self, n=1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            if self.video:
                self.regions["vram"] = bytes(self.game.vram)
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def type(self, at, frames=3):
        self.game.at = at
        self.tick(frames)

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events if kind == "layout"]


def cells(x0, y0, places):
    return [[x0 + 12 * c, y0 + 16 * r, 12, 16] for r, c in places]


def test_a_line_from_several_strings_runs_on_and_is_boxed_once_drawn():
    game = Game(["『そら", "は", "あおい』"])
    run = Run(game)
    for at in range(3):
        run.type(at)
    assert run.said() == ["『そらはあおい』"]
    run.tick(10)
    assert run.layouts() == []
    places = [(0, c) for c in range(8)]
    game.ink(places)
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["glyphs"] == cells(26, 182, places)
    assert lay["box"] == [26, 182, 96, 16]
    assert [e for kind, e in run.events if kind == "text"][0]["window"] == "message"


def test_a_leading_blank_takes_its_place_and_a_long_line_wraps_one_in():
    line = "「" + "か" * 21 + "」"                         # 23 after the blank: 20 on the first row, 3 on the next
    game = Game(["　" + line])
    run = Run(game)
    run.type(0)
    run.tick(25)
    assert run.said() == [line]
    places = [(0, c) for c in range(1, 21)] + [(1, c) for c in range(1, 4)]
    game.ink(places)
    run.tick(10)
    assert run.layouts()[0]["glyphs"] == cells(26, 182, places)


def test_the_next_line_closes_it():
    game = Game(["「あ」", "「い」"])
    run = Run(game)
    run.type(0)
    game.ink([(0, 0), (0, 1), (0, 2)])
    run.tick(10)
    assert run.layouts()[-1] is not None
    game.clear()
    run.type(1, frames=2)
    assert run.layouts()[-1] is None and run.said() == ["「あ」", "「い」"]


def test_another_picture_size_or_no_video_memory_gets_no_layout():
    for kw in ({"size": (256, 240)}, {"video": False}):
        game = Game(["「あ」"])
        run = Run(game, **kw)
        run.type(0)
        game.ink([(0, 0), (0, 1), (0, 2)])
        run.tick(10)
        assert run.said() == ["「あ」"] and run.layouts() == []


def test_a_closing_bracket_that_would_begin_a_row_hangs_at_the_end_of_the_row():
    line = "『" + "あ" * 20 + "』"                         # 22: the bracket takes the row's 22nd cell
    game = Game([line])
    run = Run(game)
    run.type(0)
    places = [(0, c) for c in range(22)]
    game.ink(places)
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["glyphs"] == cells(26, 182, places) and lay["box"] == [26, 182, 264, 16]


def test_a_line_whose_bracket_is_open_runs_on_after_a_press_where_it_left_off():
    game = Game(["「そらは", "あおい」"])
    run = Run(game)
    run.type(0, frames=25)                               # said once nothing new has begun for a while
    game.ink([(0, c) for c in range(4)])
    run.tick(10)
    run.type(1)                                          # after the press the line goes on in the same canvas
    assert run.said() == ["「そらは", "あおい」"]
    game.ink([(0, c) for c in range(4, 8)])
    run.tick(10)
    assert [lay["glyphs"] for lay in run.layouts() if lay] == [cells(26, 182, [(0, c) for c in range(4)]),
                                                              cells(26, 182, [(0, c) for c in range(4, 8)])]


def test_a_line_without_an_open_bracket_is_followed_by_one_that_starts_afresh():
    game = Game(["そらは", "あおい", "「く", "も」"])
    run = Run(game)
    run.type(0, frames=25)
    game.ink([(0, c) for c in range(3)])
    run.tick(10)
    game.clear()
    run.type(1, frames=25)
    game.ink([(0, c) for c in range(3)])
    run.tick(10)
    game.clear()
    run.type(2, frames=25)                               # a bracket of its own: also afresh, then closed
    run.type(3)
    game.ink([(0, c) for c in range(4)])
    run.tick(10)
    assert run.said() == ["そらは", "あおい", "「く", "も」"]
    boxed = [lay["glyphs"] for lay in run.layouts() if lay]
    assert boxed[:2] == [cells(26, 182, [(0, c) for c in range(3)])] * 2
    assert boxed[-1] == cells(26, 182, [(0, c) for c in range(2, 4)])
