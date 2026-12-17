"""Shin Megami Tensei II's layout (games/sfc/SFC-819B137D.lua): each character boxed by the ink it adds to the
window's picture as it is drawn, laid out once the page stands, where the tile map shows the picture. Invented
glyph pictures and characters."""

import os
from pathlib import Path

import pytest

np = pytest.importorskip("numpy")

from yomikata import reader as rd  # noqa: E402
from yomikata.bundle import bundle  # noqa: E402

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/sfc/SFC-819B137D.lua"
CODE, AT, ROW, MODE, WINDOW = 0x0504, 0x0808, 0x0818, 0x0945, 0x2900
MAP, TILES, WINDOW_TILE, ACROSS, TILE_ROWS = 0x6000, 0xB700, 0x170, 24, 6
FIRST = 0x180
TABLE = "0100=甲\n0101=乙\n0102=丙\n".encode()
CODES = {"甲": 0x100, "乙": 0x101, "丙": 0x102, "　": 0x000}


def glyph(seed, width):
    """An invented picture 12 high: ink in its first and last columns, the rest from `seed`."""
    rng = np.random.default_rng(seed)
    pixels = rng.random((12, width)) < 0.5
    pixels[:, 0] = pixels[:, -1] = True
    return pixels


GLYPHS = {"甲": glyph(1, 7), "乙": glyph(2, 5), "丙": glyph(3, 9)}


def picture(drawn):
    """The window's picture in work RAM: `drawn` (line, x, character) in the text's colour on the window's."""
    pixels = np.ones((TILE_ROWS * 8, ACROSS * 8), dtype=np.uint8)               # the window: colour 1
    for line, x, c in drawn:
        if c in GLYPHS:
            g = GLYPHS[c]
            pixels[16 * line:16 * line + 12, x:x + g.shape[1]][g] = 2              # the text: colour 2
    out = bytearray(ACROSS * TILE_ROWS * 16)
    for ty in range(TILE_ROWS):
        for tx in range(ACROSS):
            for y in range(8):
                row = pixels[8 * ty + y, 8 * tx:8 * tx + 8]
                at = (ty * ACROSS + tx) * 16 + 2 * y
                out[at] = int(np.packbits(row & 1)[0])
                out[at + 1] = int(np.packbits(row >> 1)[0])
    return bytes(out)


def video(pic, rows=3, copied=True):
    """Video memory: the map shows the window at row 16, column 4, `rows` text rows of it, and its tiles hold the
    picture where the game has `copied` it."""
    out = bytearray(0x10000)
    for tile_row in range(2 * rows):
        for column in range(ACROSS):
            at = MAP + 2 * ((16 + tile_row) * 32 + 4 + column)
            out[at:at + 2] = (0x2000 | (WINDOW_TILE + tile_row * ACROSS + column)).to_bytes(2, "little")
    if copied:
        out[TILES:TILES + len(pic)] = pic
    return bytes(out)


def memory(pic, code=0, at=0x900, row=1, mode=0x09):
    ram = bytearray(0x20000)
    ram[WINDOW:WINDOW + len(pic)] = pic
    ram[CODE:CODE + 2] = code.to_bytes(2, "little")
    ram[AT:AT + 2] = at.to_bytes(2, "little")
    ram[ROW:ROW + 2] = row.to_bytes(2, "little")
    ram[MODE] = mode
    header = b"DIGITAL " + bytes(20) + bytes.fromhex("a79d5862")

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0x00FFC0 <= address < 0x00FFC0 + len(header):
            return header[address - 0x00FFC0:address - 0x00FFC0 + size]
        return b""
    return read


def typing(page, late=(), inkless=(), still=40, **kw):
    """The frames of `page` (lines of (x, character)) typed a character a frame, then standing `still` frames.
    A character whose index is in `late` has its ink drawn a frame after its number; one in `inkless`, none."""
    blank = picture([])
    frames = [(memory(blank, **kw), blank)]
    drawn, n, code = [], 0, 0
    for line, chars in enumerate(page):
        for i, (x, c) in enumerate(chars):
            code = CODES[c]
            at, row = FIRST + 0x10 * i + 0x200 * line, 2 * line + 1
            before = picture(drawn)
            if n not in inkless:
                drawn.append((line, x, c))
            after = picture(drawn)
            if n in late:
                frames.append((memory(before, code, at, row, **kw), before))
                frames.append((memory(after, code, at, row, **kw), after))
            else:
                frames.append((memory(after, code, at, row, **kw), after))
            n += 1
    last = frames[-1]
    return frames + [last] * still


def run(frames, rows=3, copied=True, video_memory=True):
    """`frames`: (work RAM read, the window's picture) a frame each."""
    regions = {"vram": video(frames[0][1], rows, copied)} if video_memory else {}
    with rd.Reader(frames[0][0], platform="sfc", game_id="SFC-819B137D", regions=regions,
                   data={"tbl": TABLE}) as r:
        r.load(bundle(SCRIPT), "SFC-819B137D.lua")
        events = []
        for frame, (read, pic) in enumerate(frames, 1):
            r.read = read
            if video_memory:
                r.regions["vram"] = video(pic, rows, copied)
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


PAGE = [[(0, "甲"), (9, "乙")], [(0, "丙"), (10, "　"), (20, "甲")]]
# Cells the pen steps by: to the next character's ink, or GAP (2) past a character's own before a space or at a
# row's end; the space the rest of the way.
BOXES = [[32, 123, 9, 12], [41, 123, 7, 12], None, [32, 139, 11, 12], [43, 139, 9, 12], [52, 139, 9, 12]]


def test_each_character_is_boxed_by_the_ink_it_added():
    said, layouts = run(typing(PAGE))
    assert [e["text"] for e in said] == ["甲乙\n丙　甲"] and said[0]["window"] == "message"
    assert len(layouts) == 1 and layouts[0]["glyphs"] == BOXES
    assert layouts[0]["box"] == [32, 123, 192, 32] and layouts[0]["space"] == [256, 224]


def test_ink_drawn_a_frame_late_is_still_its_characters():
    said, layouts = run(typing(PAGE, late=(1, 4)))
    assert layouts[-1]["glyphs"] == BOXES


def test_a_page_with_a_character_that_added_no_ink_has_no_layout():
    said, layouts = run(typing(PAGE, inkless=(1,)))
    assert len(said) == 1 and layouts == []


def test_the_boxes_go_when_the_next_page_is_typed():
    frames = typing(PAGE) + typing([[(0, "乙"), (5, "丙")]])    # the game wipes the window first: a blank frame
    said, layouts = run(frames)
    assert [e["text"] for e in said] == ["甲乙\n丙　甲", "乙丙"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[-1]["glyphs"] == [[32, 123, 5, 12], [37, 123, 11, 12]]


def test_a_row_the_map_doesnt_show_has_no_boxes():
    said, layouts = run(typing(PAGE), rows=1)
    assert layouts[-1]["glyphs"][:2] == BOXES[:2] and layouts[-1]["glyphs"][2:] == [None] * 4
    assert layouts[-1]["box"] == [32, 123, 192, 16]


def test_another_mode_a_picture_not_copied_or_no_video_memory_has_no_layout():
    for frames, kw in ((typing(PAGE, mode=0x00), {}), (typing(PAGE), {"copied": False}),
                       (typing(PAGE), {"video_memory": False})):
        said, layouts = run(frames, **kw)
        assert len(said) == 1 and layouts == []


def test_the_boxes_come_back_with_the_pages_picture():
    frames = typing(PAGE)
    stood = frames[-1]
    over = picture([(0, 0, "丙")])                     # something drawn over the window meanwhile
    read = memory(over, CODES["甲"], FIRST + 0x10 * 2 + 0x200, 3)
    said, layouts = run(frames + [(read, over)] * 5 + [stood] * 5)
    assert [e["text"] for e in said] == ["甲乙\n丙　甲"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[0]["glyphs"] == layouts[-1]["glyphs"] == BOXES
