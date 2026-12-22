"""Persona 2: Batsu's layout (games/ps1/SLPS-02785.lua, lib/persona2.lua): a message's characters are drawn in
12-wide cells a code at a time from the window's first row (its object's +0x2C, x and y), rows its +0x34 apart;
a full-width space at a row's start is drawn but not said. A page cleared with more after it, or a name put in
by code, has no layout. Invented text."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, sparse  # noqa: E402

TABLE = tbl.parse((ROOT / "games/ps1/SLPS-02785.tbl").read_text(encoding="utf-8"))
BACK = {}
for _code, _ch in TABLE.chars.items():
    BACK.setdefault(_ch, _code)
NEWLINE, CLEAR, END, WAIT, NAME = (bytes.fromhex(h) for h in ("0111", "0211", "0311", "0611", "2011"))
SCENE_AT, OBJECT_AT = 0x80150000, 0x80170000


def codes(s: str) -> bytes:
    return b"".join(BACK[ch] for ch in s)


def memory(message: bytes = b"", up: bool = True, corner=(16, 170), pitch: int = 14):
    """The window up on `message` (the scene's only one), its first row at `corner`."""
    window = bytearray(0x40)
    struct.pack_into("<H", window, 0x04, 0x5290)
    struct.pack_into("<I", window, 0x0C, SCENE_AT + len(message))
    window[0x14] = 0x44 if up else 0x40
    struct.pack_into("<hh", window, 0x2C, *corner)
    struct.pack_into("<H", window, 0x34, pitch)
    return sparse({0x80022A90: struct.pack("<I", 0x0C008999), 0x8003236C: struct.pack("<I", 0x0C00CC16),
                   0x8004A498: struct.pack("<I", 0x0C011C00), 0x800EC014: struct.pack("<I", SCENE_AT),
                   0x8007CEA0: struct.pack("<I", OBJECT_AT), SCENE_AT: message + END + bytes(64),
                   OBJECT_AT: bytes(window)})


def cells(rows, x=16, y=170, pitch=14):
    """The glyphs of rows of (first column, characters), a line break between."""
    out = []
    for r, (first, row) in enumerate(rows):
        if r:
            out.append(None)
        out += [[x + 12 * (first + c), y + pitch * r, 12, 12] for c in range(len(row))]
    return out


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(up=False), platform="ps1", game_id="SLPS-02785",
                                data={"tbl": (ROOT / "games/ps1/SLPS-02785.tbl").read_bytes()})
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-02785.lua"), "SLPS-02785.lua")
        self.reader.take()

    def show(self, *args, **kwargs):
        self.frame += 1
        self.reader.read = memory(*args, **kwargs)
        self.reader.frame(self.frame)
        self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def test_a_message_is_cells_from_the_windows_first_row_a_leading_space_kept_in_its_column():
    run = Run()
    run.show(codes("なまえ") + NEWLINE + codes("　あいう") + NEWLINE + codes("　えお") + WAIT)
    assert run.said() == ["なまえ\nあいう\nえお"]
    [layout] = run.layouts()
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == cells([(0, "なまえ"), (1, "あいう"), (1, "えお")])
    assert layout["box"] == [16, 170, 48, 40]


def test_the_corner_and_rows_step_come_from_the_window_and_a_trailing_clear_is_fine():
    run = Run()
    run.show(codes("あい") + NEWLINE + codes("う") + WAIT + CLEAR, corner=(40, 20), pitch=16)
    assert run.layouts()[-1]["glyphs"] == cells([(0, "あい"), (0, "う")], x=40, y=20, pitch=16)


def test_a_second_page_or_a_name_by_code_has_no_layout():
    run = Run()
    run.show(codes("あい") + WAIT + CLEAR + codes("うえ"))
    run.show(codes("あい") + NAME + codes("う"))
    assert len(run.said()) == 2
    assert run.layouts() == []


def test_the_layout_closes_with_the_window_and_on_a_loaded_state():
    run = Run()
    run.show(codes("あい"))
    run.show(codes("あい"), up=False)
    assert run.layouts()[-1] is None
    run.show(codes("うえ"))
    assert run.layouts()[-1] is not None
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None
