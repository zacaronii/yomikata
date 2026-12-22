"""Amagami's layout (games/ps2/SLPS-25918.lua): each character of the window is a sprite of its own in the frame's
draw lists (DMA chains from the ordering tables whose places are at 0x0029CE48), drawn twice, its shadow first and
then itself 2 left and a field line up, the window's last character first. The speaker's name takes three cells,
then the page a cell a character, 23 apart, its rows 22 field lines apart. Laid out only when the tables that hold
characters agree and end with the page. Invented text."""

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

OPEN = [0, 14, 0, 4, 2]
TABLES = (0x00560000, 0x00561000, 0x00562000)
OFFSET_X, OFFSET_Y = 1728, 1936
LEFT, TOP = 44, 294                    # the window's first cell on the frame


def values(text: str) -> list[int]:
    return [7 if c == "\n" else int.from_bytes(c.encode("cp932"), "big") for c in text]


def listed(vals) -> bytes:
    return (struct.pack("<5I", 0, 2 * len(vals) + 1, 2 * len(vals) + 1, 0, 401) + bytes(0x30 - 20)
            + b"".join(struct.pack("<I", 2 * v + 1) for v in vals))


def chain(base: int, cells) -> bytes:
    """An ordering table at `base`: a tag to the first packet, then a packet a sprite for each of `cells` (frame x, y
    of the character) as the game draws them: last first, each its shadow, then itself; an end tag after them."""
    sprites = []
    for x, y in reversed(cells):
        gx, gy = (x + OFFSET_X) * 16, (y // 2 + OFFSET_Y) * 16
        sprites += [(gx + 32, gy + 16), (gx, gy)]
    out = bytearray(struct.pack("<QQ", (2 << 28) | ((base + 16) << 32), 0x1000))
    for gx, gy in sprites:
        here = base + len(out)
        out += struct.pack("<QQ", 5 | (2 << 28) | ((here + 0x60) << 32), 0x5000000500002000)
        out += bytes(32)
        out += struct.pack("<QQ", 1 | (1 << 58) | (4 << 60), 0x5353)
        out += struct.pack("<QQQQ", 0, gx | gy << 16, 0, (gx + 24 * 16) | (gy + 14 * 16) << 16)
    out += struct.pack("<QQ", 7 << 28, 0x1000)
    return bytes(out)


def memory(page_values, drawn=None, other=None):
    """The window's two lists holding `page_values`, all typed, and the ordering tables drawing `drawn` (frame
    cells): the first two tables (the third empty), or `other` in the second."""
    def held(at):
        return struct.pack("<3I", 0x300, 0x0109EA24, at)
    chunks = {0x001001E8: struct.pack("<I", 0x44805800), 0x00139000: struct.pack("<I", 0x0080802D),
              0x0020D1B4: struct.pack("<3I", 0x00EDFEF4, 0, 0x00EDFECC),
              0x00EDFECC: held(0x00B3FBB4), 0x00EDFEF4: held(0x00B3F854),
              0x00B3F854: listed(page_values), 0x00B3FBB4: listed(page_values),
              0x0029CE48: struct.pack("<3I", *TABLES)}
    for base, cells in zip(TABLES, (drawn, other if other is not None else drawn, None)):
        chunks[base] = chain(base, cells) if cells else struct.pack("<QQ", 7 << 28, 0x1000)
    return sparse(chunks)


def grid(rows, top=TOP, name=False):
    """The cells of the window's rows (strings), a name's three cells first; and the glyphs of the said text (None
    where nothing is drawn)."""
    cells, glyphs = [], []
    if name:
        cells += [(LEFT + 23 * k, top) for k in range(3)]
    for r, row in enumerate(rows):
        x = LEFT + (69 if name else 0)
        if r:
            glyphs.append(None)
        for c in row:
            cell = (x, top + 44 * r)
            cells.append(cell)
            glyphs.append([cell[0], cell[1], 23, 28] if c != "\u3000" else None)
            x += 23
    return cells, glyphs


class Run:
    def __init__(self):
        self.reader = rd.Reader(memory([1]), platform="ps2", game_id="SLPS-25918")
        self.reader.load(bundle(ROOT / "games/ps2/SLPS-25918.lua"), "SLPS-25918.lua")
        self.reader.take()
        self.frame, self.events = 0, []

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


def test_a_page_is_laid_out_from_its_characters_in_the_draw_lists():
    page = "あいう\nえお　か"
    cells, glyphs = grid(["あいう", "えお　か"])
    run = Run()
    run.show(OPEN + [2] + values(page), cells)
    assert run.said() == [page]
    [layout] = run.layouts()
    assert layout["space"] == [640, 448]
    assert layout["glyphs"] == glyphs
    assert layout["box"] == [LEFT, TOP, 92, 72]


def test_a_named_page_leaves_the_names_three_cells_out_and_the_pages_before_are_passed_by():
    before, _ = grid(["そらうみ"])
    cells, glyphs = grid(["「やま」"], top=TOP + 44, name=True)
    run = Run()
    run.show(OPEN + [0] + values("たろ") + [8, 2, 2] + values("「やま」"), before + cells)
    assert run.said() == ["「やま」"]
    [layout] = run.layouts()
    assert layout["glyphs"] == glyphs
    assert layout["box"] == [LEFT + 69, TOP + 44, 92, 28]


def test_no_layout_when_the_lists_disagree_or_hold_other_characters():
    page = "あいう"
    cells, _ = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), cells, other=cells[:2])
    assert run.said() == [page] and run.layouts() == []
    run = Run()
    run.show(OPEN + [2] + values(page), cells[:2] + [(cells[2][0] + 1, cells[2][1])])  # not a pen's step on
    assert run.said() == [page] and run.layouts() == []
    run = Run()
    run.show(OPEN + [2] + values(page), cells[:2])  # fewer characters than the page has
    assert run.said() == [page] and run.layouts() == []


def test_a_layout_waits_for_the_characters_and_goes_with_the_next_page():
    page, nxt = "あいう", "えお"
    cells, glyphs = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), None)
    run.show(OPEN + [2] + values(page), cells)
    assert run.said() == [page]
    assert [l and l["glyphs"] for l in run.layouts()] == [glyphs]
    later, _ = grid([nxt])
    run.show(OPEN + [2] + values(nxt), later)
    assert run.said() == [page, nxt]
    assert [l and l["glyphs"] for l in run.layouts()][1:] == [None, grid([nxt])[1]]
