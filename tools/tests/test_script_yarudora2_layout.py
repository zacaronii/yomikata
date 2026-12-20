"""Yarudora Vol. 2's layout (games/ps1/SCPS-10056.lua, lib/yarudora_canvas.lua): each line one string, typed into the
canvas in video memory that the game shows with sprites listed for the video chip; 12 dots a character, 21 to a row,
the next row one character in and 16 dots lower. Laid out once each character's cell has ink. Invented text."""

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
SCRIPT = ROOT / "games/ps1/SCPS-10056.lua"
BUILD = {0x80013124: 0x0C0049DD, 0x80038250: 0x0C00CE59}
TOKEN, TYPING, AT, LIST = 0x80121DE4, 0x801FFE00, 0x80188A00, 0x8007BE44


def sprite(x: int, y: int) -> bytes:
    return struct.pack("<IIhhII", 0x0407E0E4, 0x65808080, x, y, 0x7FE6 << 16 | 80 << 8 | 64, 48 << 16 | 192)


class Game:
    def __init__(self, x=26, y=182):
        self.line, self.typing = None, False
        self.vram = bytearray(1024 * 512 * 2)
        self.list = sprite(x, y)

    def type(self, line: str):
        self.line, self.typing = line.encode("cp932"), True

    def typed(self):
        self.typing = False                          # the scene goes on to the wait for a press

    def ink(self, cells):
        for row, column in cells:
            cx, cy = 12 * column + 5, 16 * row + 5
            u, page = (64 + cx, 384) if cx < 192 else (cx - 192, 448)
            a = 2 * ((256 + 80 + cy) * 1024 + page + u // 4)
            struct.pack_into("<H", self.vram, a, struct.unpack_from("<H", self.vram, a)[0] | 1 << 4 * (u % 4))

    def clear(self):
        self.vram[:] = bytes(len(self.vram))

    def memory(self):
        chunks = {a: struct.pack("<I", v) for a, v in BUILD.items()}
        blob = (self.line or b"") + b"\0#!\0"
        wait = AT + len(self.line or b"") + 1
        chunks[TOKEN] = struct.pack("<I", AT if self.typing else wait)
        chunks[TYPING] = struct.pack("<I", AT + 2 if self.typing else wait + 1)
        chunks[AT] = blob + bytes(500)
        lists = bytearray(0x4000)
        lists[LIST - 0x8007B000:LIST - 0x8007B000 + len(self.list)] = self.list
        chunks[0x8007B000] = bytes(lists)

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
        self.reader = rd.Reader(game.memory(), platform="ps1", game_id="SCPS-10056", regions=self.regions)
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

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events if kind == "layout"]


def cells(x0, y0, places):
    return [[x0 + 12 * c, y0 + 16 * r, 12, 16] for r, c in places]


def test_a_line_is_boxed_once_its_cells_are_drawn():
    game = Game()
    run = Run(game)
    game.type("「そらだ」")
    run.tick(3)
    assert run.said() == ["「そらだ」"] and run.layouts() == []
    game.typed()
    game.ink([(0, c) for c in range(5)])
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["window"] == "message" and lay["glyphs"] == cells(26, 182, [(0, c) for c in range(5)])
    assert lay["box"] == [26, 182, 60, 16]


def test_a_long_line_wraps_and_a_leading_blank_takes_its_place():
    line = "「" + "あ" * 21 + "」"                        # 23: 21 on the first row, then 2 one in
    game = Game()
    run = Run(game)
    game.type("　" + line)
    run.tick(3)
    assert run.said() == [line]
    places = [(0, c) for c in range(1, 21)] + [(1, c) for c in range(1, 4)]
    game.typed()
    game.ink(places)
    run.tick(10)
    assert run.layouts()[0]["glyphs"] == cells(26, 182, places)


def test_the_next_line_closes_it_and_a_moved_canvas_is_boxed_where_it_shows():
    game = Game(x=30, y=150)
    run = Run(game)
    game.type("「あ」")
    run.tick(3)
    game.typed()
    game.ink([(0, 0), (0, 1), (0, 2)])
    run.tick(10)
    assert run.layouts()[0]["glyphs"][0] == [30, 150, 12, 16]
    game.clear()
    game.type("「い」")
    run.tick(2)
    assert run.layouts()[-1] is None and run.said() == ["「あ」", "「い」"]


def test_another_picture_size_or_no_video_memory_gets_no_layout():
    for kw in ({"size": (256, 240)}, {"video": False}):
        game = Game()
        run = Run(game, **kw)
        game.type("「あ」")
        run.tick(3)
        game.typed()
        game.ink([(0, 0), (0, 1), (0, 2)])
        run.tick(10)
        assert run.said() == ["「あ」"] and run.layouts() == []
