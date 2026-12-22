"""Tales of Destiny's layout (games/ps1/SLPS-01100.lua): the window's text is one picture shown at the window's
place (0x801BEA20: x, y, width, height); its characters are on a 16 by 16 grid from that corner, a page's row to
each row (the name in the first). A space has no box; a page with a one-byte character isn't laid out.
Invented text."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, sparse  # noqa: E402

TEXT, READING, STATE, WINDOW = 0x801C1870, 0x801BEA34, 0x801BEA3A, 0x801BEA20


def memory(page: str = "", state: int = 3, window=(8, 160, 240, 64)):
    """The window showing `page` (a one-page stretch, typed whole), at `window`."""
    stretch = page.encode("cp932")
    return sparse({0x800B0840: struct.pack("<I", 0x0C03DFA3), 0x80161B20: struct.pack("<I", 0x0C0586CF),
                   0x80123B38: struct.pack("<I", 0x0C04A19D), TEXT: stretch + bytes(32),
                   WINDOW: struct.pack("<hhhh", *window) + bytes(12) + struct.pack("<I", 0) + bytes(2)
                   + struct.pack("<H", state)})


def cells(rows, x=8, y=160):
    """The glyphs of rows of `rows` characters each (None for a space), a line break between."""
    out = []
    for r, row in enumerate(rows):
        if r:
            out.append(None)
        out += [None if ch == "　" else [x + 16 * c, y + 16 * r, 16, 16] for c, ch in enumerate(row)]
    return out


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(state=0), platform="ps1", game_id="SLPS-01100")
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-01100.lua"), "SLPS-01100.lua")
        self.reader.picture(256, 240)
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


def test_a_page_is_a_grid_of_cells_from_the_windows_corner():
    run = Run()
    run.show("なまえ\n「あいう」")
    assert run.said() == ["なまえ\n「あいう」"]
    [layout] = run.layouts()
    assert layout["space"] == [256, 240]
    assert layout["glyphs"] == cells(["なまえ", "「あいう」"])
    assert layout["box"] == [8, 160, 80, 32]


def test_a_space_has_no_box_and_the_window_can_be_elsewhere():
    run = Run()
    run.show("なまえ\n「あい\n　うえ」", window=(8, 16, 240, 64))
    assert run.layouts()[-1]["glyphs"] == cells(["なまえ", "「あい", "　うえ」"], y=16)
    assert run.layouts()[-1]["box"] == [8, 16, 64, 48]


def test_a_page_with_a_one_byte_character_or_too_big_has_no_layout():
    run = Run()
    run.show("なまえ\nAあい")
    run.show("な\nあ\nい\nう\nえ")        # five rows in a window of four
    assert len(run.said()) == 2
    assert run.layouts() == []


def test_the_layout_closes_with_the_window_and_on_a_loaded_state():
    run = Run()
    run.show("なまえ\n「あ」")
    run.show(state=0)
    assert run.layouts()[-1] is None
    run.show("なまえ\n「い」")
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None
