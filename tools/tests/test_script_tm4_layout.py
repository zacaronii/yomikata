"""Tokimeki Memorial 4's layout (games/psp/NPJH50127.lua): each character of the window is a 16 by 16 sprite on a
grid of 16 from (16, 220): the name's three cells, the opening bracket, the page after it, its later rows under its
first character (x 80). Laid out only when both display list buffers (0x08B22000, 0x08BA2000) hold that run of
sprites, cell for cell. Invented text."""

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

LISTS = (0x08B22000, 0x08BA2000)
SIZE = 0x80000


def display(base: int, sprites) -> bytes:
    """A display list buffer at `base` drawing `sprites` (x, y, w, h) as the game does, each its own JUMP over its
    two vertices, then the vertex type, base, vertex address and a two-vertex sprite; a RET after them."""
    out = bytearray(b"\0" * 0x100)
    for x, y, w, h in sprites:
        here = base + len(out)
        vertices = here + 4
        out += struct.pack("<I", 0x08000000 | ((vertices + 20) & 0xFFFFFF))
        out += struct.pack("<HHhhhHHhhh", 0, 0, x, y, 0, 16, 16, x + w, y + h, 0)
        out += struct.pack("<IIII", 0x12800102, 0x10000000 | ((vertices >> 8) & 0xF0000),
                           0x01000000 | (vertices & 0xFFFFFF), 0x04060002)
    out += struct.pack("<I", 0x0B000000)
    return bytes(out) + b"\0" * (SIZE - len(out))


def memory(page: str = "", name: str = "だれか", typed: bool = True, thought: int = 0, lists=None):
    """The window with `page` typed (or typing), `name` speaking, and display lists drawing `lists` (both buffers
    the same sprites, or a pair)."""
    line = page.encode("cp932") + b"\0"
    total = len(page)
    chunks = {0x08804100: struct.pack("<I", 0x03200008), 0x08900000: struct.pack("<I", 0x8C430004),
              0x08850270: struct.pack("<I", 0x27BDFE60), 0x0915BE94: struct.pack("<I", thought), 0x0915C3D8: line,
              0x09FBF80C: name.encode("cp932") + b"\0", 0x09FBF82C: line,
              0x0919E254: struct.pack("<II", total, total if typed else total // 2)}
    pair = lists if isinstance(lists, tuple) else (lists, lists)
    for base, sprites in zip(LISTS, pair):
        if sprites is not None:
            chunks[base] = display(base, sprites)
    return sparse(chunks)


def cells(rows, name=3):
    """The cells (x, y, 16, 16) of the name's `name` characters, the bracket and the page's `rows` (strings), in
    order; and the glyphs of the said text (None for a space or line break)."""
    out, glyphs = [], []
    column = 3 - name
    for r, row in enumerate(rows):
        if r:
            glyphs.append(None)
            column = 4
        for ch in row:
            cell = [16 + 16 * column, 220 + 16 * r, 16, 16]
            out.append(tuple(cell))
            glyphs.append(None if ch == "\u3000" else cell)
            column += 1
    return out, glyphs


class Run:
    def __init__(self, picture=(480, 270)):
        self.frame, self.events = 0, []
        self.reader = rd.Reader(memory(), platform="psp", game_id="NPJH50127")
        self.reader.load(bundle(ROOT / "games/psp/NPJH50127.lua"), "NPJH50127.lua")
        self.reader.picture(*picture)
        self.reader.take()

    def show(self, frames=10, **kwargs):
        self.reader.read = memory(**kwargs)
        for _ in range(frames):
            self.frame += 1
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def test_a_page_is_laid_out_where_both_display_lists_draw_it():
    run = Run()
    drawn, glyphs = cells(["だれか「あい\u3000う", "えお」"])
    run.show(page="あい\u3000う\nえお", lists=drawn)
    assert run.said() == ["だれか「あい\u3000う\nえお」"]
    [layout] = run.layouts()
    assert layout["glyphs"] == glyphs
    assert layout["box"] == [16, 220, 128, 32]
    assert layout["space"] == [480, 270]        # the picture is the game's 480 by 272, its last rows cut


def test_no_name_starts_at_the_bracket_and_a_full_picture_is_the_whole_space():
    run = Run(picture=(480, 272))
    drawn, glyphs = cells(["（そらだ）"], name=0)
    run.show(page="そらだ", name="\u3000\u3000\u3000", thought=1, lists=drawn)
    assert run.said() == ["（そらだ）"]
    [layout] = run.layouts()
    assert layout["glyphs"] == glyphs              # the said text starts at the bracket
    assert layout["box"] == [64, 220, 80, 16]
    assert layout["space"] == [480, 272]


def test_no_layout_unless_both_lists_draw_the_run_cell_for_cell():
    drawn, _ = cells(["だれか「あいう」"])
    moved = [(x, y + 16, w, h) for x, y, w, h in drawn]
    for lists in [None, moved, (drawn, None), (drawn, moved), drawn[:-1]]:
        run = Run()
        run.show(page="あいう", lists=lists)
        assert run.said() == ["だれか「あいう」"]
        assert run.layouts() == [], lists


def test_a_name_not_three_cells_long_has_no_layout():
    run = Run()
    drawn, _ = cells(["だれ「あいう」"], name=2)
    run.show(page="あいう", name="だれ", lists=drawn)
    assert run.said() == ["だれ「あいう」"]
    assert run.layouts() == []


def test_the_layout_closes_as_the_next_page_types_and_on_a_loaded_state():
    run = Run()
    first, _ = cells(["だれか「あいう」"])
    second, _ = cells(["だれか「かきくけ」"])
    run.show(page="あいう", lists=first)
    run.show(frames=1, page="かきくけ", typed=False, lists=first)
    assert run.layouts()[-1] is None
    run.show(page="かきくけ", lists=second)
    assert run.layouts()[-1]["box"] == [16, 220, 144, 16]
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None
