"""Shin Megami Tensei if…'s layout (games/sfc/SHVC-AMXJ.lua): the window's glyphs boxed where the tile map shows its
picture, while the screen's mode is the window's and video memory holds the picture the script read. Invented
glyph pictures and characters."""

import os
from pathlib import Path

import pytest

np = pytest.importorskip("numpy")

from yomikata import reader as rd  # noqa: E402
from yomikata.bundle import bundle  # noqa: E402
from yomikata.romfont import text_hash  # noqa: E402

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/sfc/SHVC-AMXJ.lua"
WINDOW, MODE, MAP, TILES, FIRST = 0x2900, 0x0945, 0x6000, 0xB700, 0x170
ACROSS, TILE_ROWS = 24, 6


def glyph(seed, width):
    """An invented picture 12 high: ink in its first and last columns, the rest from `seed`."""
    rng = np.random.default_rng(seed)
    pixels = rng.random((12, width)) < 0.5
    pixels[:, 0] = pixels[:, -1] = True
    return pixels


GLYPHS = {"甲": glyph(1, 7), "乙": glyph(2, 5), "丙": glyph(3, 9)}
DICTIONARY = ("# widths 9 7 5\n" + "".join(
    f"{text_hash(np.packbits(p.astype(np.uint8), axis=1).tobytes())}={c}\n" for c, p in GLYPHS.items())).encode()


def picture(rows):
    """The window's picture in work RAM: `rows` of (x, character) drawn in the text's colour on the window's."""
    pixels = np.ones((TILE_ROWS * 8, ACROSS * 8), dtype=np.uint8)               # the window: colour 1
    for r, row in enumerate(rows):
        for x, c in row:
            g = GLYPHS[c]
            pixels[16 * r:16 * r + 12, x:x + g.shape[1]][g] = 2                   # the text: colour 2
    out = bytearray(ACROSS * TILE_ROWS * 16)
    for ty in range(TILE_ROWS):
        for tx in range(ACROSS):
            for y in range(8):
                row = pixels[8 * ty + y, 8 * tx:8 * tx + 8]
                at = (ty * ACROSS + tx) * 16 + 2 * y
                out[at] = int(np.packbits(row & 1)[0])
                out[at + 1] = int(np.packbits(row >> 1)[0])
    return bytes(out)


def video(shown, rows=3, tiles=None):
    """Video memory: the map shows the window at row 16, column 4, `rows` text rows of it, and its tiles hold
    `tiles` (what the game copied)."""
    out = bytearray(0x10000)
    for tile_row in range(2 * rows):
        for column in range(ACROSS):
            at = MAP + 2 * ((16 + tile_row) * 32 + 4 + column)
            out[at:at + 2] = (0x2000 | (FIRST + tile_row * ACROSS + column)).to_bytes(2, "little")
    out[TILES:TILES + len(tiles if tiles is not None else shown)] = tiles if tiles is not None else shown
    return bytes(out)


def memory(window, mode=0x09):
    ram = bytearray(0x20000)
    ram[WINDOW:WINDOW + len(window)] = window
    ram[MODE] = mode
    header = b"DIGITAL " + bytes(20) + bytes.fromhex("da61259e")

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0x00FFC0 <= address < 0x00FFC0 + len(header):
            return header[address - 0x00FFC0:address - 0x00FFC0 + size]
        return b""
    return read


def run(moments, video_memory=True):
    """`moments`: (work RAM read, video memory) a frame each."""
    regions = {"vram": moments[0][1]} if video_memory else {}
    with rd.Reader(moments[0][0], platform="sfc", game_id="SHVC-AMXJ", regions=regions,
                   data={"glyphs": DICTIONARY}) as r:
        r.load(bundle(SCRIPT), "SHVC-AMXJ.lua")
        events = []
        for frame, (read, shown) in enumerate(moments, 1):
            r.read = read
            if video_memory:
                r.regions["vram"] = shown
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


PAGE = [[(0, "甲"), (7, "乙")], [(0, "丙"), (20, "甲")]]


def test_a_page_is_boxed_where_the_map_shows_it():
    pic = picture(PAGE)
    said, layouts = run([(memory(pic), video(pic))] * 25)
    assert [e["text"] for e in said] == ["甲乙\n丙　甲"] and said[0]["window"] == "message"
    assert layouts[-1]["glyphs"] == [[32, 123, 7, 12], [39, 123, 5, 12], None,
                                     [32, 139, 9, 12], [41, 139, 6, 12], [52, 139, 7, 12]]
    assert layouts[-1]["box"] == [32, 123, 192, 48] and layouts[-1]["space"] == [256, 224]


def test_a_row_the_map_doesnt_show_has_no_boxes():
    pic = picture(PAGE)
    said, layouts = run([(memory(pic), video(pic, rows=1))] * 25)
    assert layouts[-1]["glyphs"][:2] == [[32, 123, 7, 12], [39, 123, 5, 12]]
    assert layouts[-1]["glyphs"][2:] == [None] * 4 and layouts[-1]["box"] == [32, 123, 192, 16]


def test_another_mode_or_a_picture_not_copied_has_no_layout():
    pic = picture(PAGE)
    for read, shown in ((memory(pic, mode=0x00), video(pic)), (memory(pic), video(pic, tiles=bytes(len(pic))))):
        said, layouts = run([(read, shown)] * 25)
        assert len(said) == 1 and layouts == []


def test_the_boxes_go_when_the_picture_changes():
    first, second = picture(PAGE), picture([[(0, "乙")]])
    said, layouts = run([(memory(first), video(first))] * 25 + [(memory(second), video(second))] * 25)
    assert [e["text"] for e in said] == ["甲乙\n丙　甲", "乙"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[-1]["glyphs"] == [[32, 123, 5, 12]]


def test_no_video_memory_no_layout():
    pic = picture(PAGE)
    said, layouts = run([(memory(pic), video(pic))] * 25, video_memory=False)
    assert len(said) == 1 and layouts == []
