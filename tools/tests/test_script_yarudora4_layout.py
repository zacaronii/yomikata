"""Yarudora Vol. 4's layout (games/ps1/SCPS-10069.lua): the game draws a line into a 264 by 48 canvas in video
memory (4-bit texels in the texture page at 384, 256 from column 64 and row 80, on into the page at 448) and shows it
with sprites whose place is in the list the game hands the video chip. A line runs on across its strings, 12 dots a
character, 21 to a row, the next row one character in and 16 dots lower. Laid out once each character's cell has ink
and has stood a few frames. Invented text."""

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

from test_script_yarudora4 import yarudora4_memory  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/ps1/SCPS-10069.lua"
LIST = 0x80084408


def enc(t: str) -> bytes:
    return t.encode("cp932")


def sprite(x: int, y: int, clut: int = 0x7FE6) -> bytes:
    """The canvas's first sprite as the game lists it: a packet of 4 words after its link."""
    return struct.pack("<IIhhII", 0x04086188, 0x65808080, x, y, clut << 16 | 80 << 8 | 64, 48 << 16 | 192)


class Game:
    def __init__(self, strings, x: int = 26, y: int = 182):
        self.strings, self.at, self.typed = strings, -1, 1
        self.vram = bytearray(1024 * 512 * 2)
        self.place(x, y)

    def place(self, x, y, clut=0x7FE6):
        self.list = sprite(x, y, clut) if x is not None else b""

    def ink(self, row: int, column: int, on: bool = True):
        """A dot of ink in a canvas cell."""
        cx, cy = 12 * column + 5, 16 * row + 5
        u, page = (64 + cx, 384) if cx < 192 else (cx - 192, 448)
        a = 2 * ((256 + 80 + cy) * 1024 + page + u // 4)
        word = struct.unpack_from("<H", self.vram, a)[0] & ~(15 << 4 * (u % 4))
        struct.pack_into("<H", self.vram, a, word | ((1 << 4 * (u % 4)) if on else 0))

    def ink_cells(self, cells):
        for row, column in cells:
            self.ink(row, column)

    def clear(self):
        self.vram[:] = bytes(len(self.vram))

    def memory(self):
        base = yarudora4_memory(False, self.strings, self.at, self.typed)
        listed = self.list

        def read(address, size):
            if LIST <= address < LIST + len(listed):
                return listed[address - LIST:address - LIST + size]
            if 0x80084000 <= address < 0x80088000:
                # the lists' stretch: the sprite where the game puts it, nothing else
                out = bytearray(size)
                for k in range(len(listed)):
                    at = LIST + k - address
                    if 0 <= at < size:
                        out[at] = listed[k]
                return bytes(out)
            return base(address, size)
        return read


class Run:
    def __init__(self, game: Game, size=(320, 240), video: bool = True):
        self.game, self.frame, self.events, self.video = game, 0, [], video
        self.regions = {"vram": bytes(game.vram)} if video else {}
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SCPS-10069", regions=self.regions)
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

    def type(self, at: int, frames: int = 3):
        self.game.at, self.game.typed = at, 1
        self.tick(frames)

    def said(self):
        return [e["text"] for _, kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for _, kind, e in self.events if kind == "layout"]


def cells(x0, y0, places):
    return [[x0 + 12 * c, y0 + 16 * r, 12, 16] for r, c in places]


def test_a_line_from_several_strings_runs_on_in_one_row_and_is_boxed_once_drawn():
    game = Game([enc("『あ"), enc("い"), enc("う』"), b"#!"])
    run = Run(game)
    for at in range(3):
        run.type(at)
    assert run.said() == ["『あいう』"]
    run.tick(10)
    assert run.layouts() == []                       # said as it types: nothing is drawn yet
    places = [(0, c) for c in range(5)]
    game.ink_cells(places)
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["space"] == [320, 240]
    assert lay["glyphs"] == cells(26, 182, places)
    assert lay["box"] == [26, 182, 60, 16]
    (text,) = [e for _, kind, e in run.events if kind == "text"]
    assert text["window"] == "message"


def test_a_long_line_wraps_after_21_and_the_next_row_starts_one_in():
    line = "『" + "あ" * 20 + "いう』"                    # 24 characters: 21 on the first row, 3 on the next
    game = Game([enc(line[:12]), enc(line[12:]), b"#!"])
    run = Run(game)
    run.type(0)
    run.type(1)
    assert run.said() == [line]
    places = [(0, c) for c in range(21)] + [(1, c) for c in range(1, 4)]
    game.ink_cells(places)
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["glyphs"] == cells(26, 182, places)
    assert lay["box"] == [26, 182, 252, 32]


def test_a_string_s_leading_blanks_take_their_places():
    game = Game([enc("　　「あ」"), b"#!"])
    run = Run(game)
    run.type(0)
    assert run.said() == ["「あ」"]
    game.ink_cells([(0, 2), (0, 3), (0, 4)])
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["glyphs"] == cells(26, 182, [(0, 2), (0, 3), (0, 4)])


def test_where_the_list_puts_the_canvas_is_where_it_is_boxed_and_a_move_closes_it():
    game = Game([enc("『あ』"), b"#!"], x=40, y=150)
    game.ink_cells([(0, 0), (0, 1), (0, 2)])
    run = Run(game)
    run.type(0)
    run.tick(10)
    assert run.layouts()[0]["glyphs"] == cells(40, 150, [(0, 0), (0, 1), (0, 2)])
    game.place(40, 160)
    run.tick(10)
    assert run.layouts()[1] is None and run.layouts()[2]["glyphs"][0] == [40, 160, 12, 16]
    game.place(None, None)                           # the canvas no longer shown
    run.tick(3)
    assert run.layouts()[-1] is None
    game.place(40, 160, clut=0x7C26)                 # a sprite of another texture isn't the canvas
    run.tick(10)
    assert run.layouts()[-1] is None


def test_a_new_string_or_the_ink_going_closes_the_layout():
    game = Game([enc("『あ』"), enc("『い』"), b"#!"])
    game.ink_cells([(0, 0), (0, 1), (0, 2)])
    run = Run(game)
    run.type(0)
    run.tick(10)
    assert len(run.layouts()) == 1
    game.clear()
    run.tick(3)
    assert run.layouts()[-1] is None
    game.ink_cells([(0, 0), (0, 1), (0, 2)])
    run.tick(10)
    assert run.layouts()[-1] is not None
    run.type(1, frames=1)                            # the next line begins to type: closed
    assert run.layouts()[-1] is None
    run.tick(10)
    assert run.said() == ["『あ』", "『い』"] and run.layouts()[-1]["glyphs"][0] == [26, 182, 12, 16]


def test_another_picture_size_or_no_video_memory_gets_no_layout():
    for kw in ({"size": (256, 240)}, {"video": False}):
        game = Game([enc("『あ』"), b"#!"])
        game.ink_cells([(0, 0), (0, 1), (0, 2)])
        run = Run(game, **kw)
        run.type(0)
        run.tick(10)
        assert run.said() == ["『あ』"] and run.layouts() == []
