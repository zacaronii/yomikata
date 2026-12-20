"""Gyakuten Kenji's layout (games/nds/C32J.lua): each character of the window is a 16 by 16 sprite, kept in the top
screen's list of sprites in main memory (a count at 0x0211D060, then 16 bytes a sprite from 0x0211D08C, the first
three halfwords its attributes). The page is laid out once its rows' sprites are all there and its ▶ shows; each box
the font's 14 by 14 cell, 1 dot right and 2 down of the sprite's corner. Invented text."""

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
SCRIPT = ROOT / "games/nds/C32J.lua"
TBL = b"0E=\xe3\x81\x84\n12=\xe3\x81\x8b\n29=\xe3\x81\xaa\n02=\xe3\x80\x82\n01=\xe3\x80\x80\n"   # い か な 。 and a blank
PAGE = b"\x12\x0e\x29\xfe\x01\x29\x02\xff\x04\x00"          # かいな / 　な。
AT = 0x02248005


def sprite(x, y, tile, palette=0):
    return struct.pack("<HHH", y, 0x4000 | x, palette << 12 | tile) + bytes(10)


def memory(sprites, at=AT):
    lst = struct.pack("<I", len(sprites)) + bytes(0x28) + b"".join(sprites)
    chunks = {0x02247F00: bytes(0x104) + PAGE, 0x021E6144: struct.pack("<I", at), 0x023FFE00: b"GYAKUKEN\0\0\0\0C32J",
              0x0211D060: lst + bytes(64)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def window(rows, x=9, y=148, arrow=True):
    out, tile = [], 1
    for r, n in enumerate(rows):
        for k in range(n):
            out.append(sprite(x + 14 * k, y + 18 * r, tile))
            tile += 1
    if arrow:
        out.append(sprite(244, y + 24, 0x30, palette=1))
    return out


def run(frames):
    """frames: the list of sprites each frame. The layout events seen."""
    lays = []
    with rd.Reader(memory(frames[0]), platform="nds", game_id="C32J", data={"tbl": TBL}) as r:
        r.load(bundle(SCRIPT), SCRIPT.name)
        r.picture(256, 384)
        said = []
        for f, sprites in enumerate(frames, 1):
            r.read = memory(sprites)
            r.frame(f)
            for kind, e in r.take():
                if kind == "layout":
                    lays.append(None if e.get("closed") else e)
                elif kind == "text":
                    said.append(e)
    return said, lays


def test_a_page_is_boxed_from_its_sprites_once_typed_and_its_arrow_shows():
    typing = [window([3, 1], arrow=False)] * 3 + [window([3, 3], arrow=False)] * 3
    said, lays = run(typing + [window([3, 3])] * 6)
    assert [e["text"] for e in said] == ["かいな\n　な。"] and said[0]["window"] == "message"
    (lay,) = lays
    cell = lambda x, y: [x + 1, y + 2, 14, 14]
    assert lay["glyphs"] == [cell(9, 148), cell(23, 148), cell(37, 148), None, None, cell(23, 166), cell(37, 166)]
    assert lay["box"] == [10, 150, 42, 32] and lay["space"] == [256, 384]


def test_a_window_elsewhere_is_boxed_where_its_sprites_are_and_a_move_closes_it():
    said, lays = run([window([3, 3], x=51, y=100)] * 6 + [window([3, 3], x=51, y=104)] * 6)
    assert lays[0]["glyphs"][0] == [52, 102, 14, 14]
    assert lays[1] is None and lays[2]["glyphs"][0] == [52, 106, 14, 14]


def test_sprites_that_do_not_match_the_page_get_no_layout():
    for sprites in (window([2]), window([3, 3, 2]), window([3, 4]), [s for s in window([3, 3])][:-1]):
        assert run([sprites] * 8)[1] == []


def test_another_picture_size_gets_no_layout():
    lays = []
    with rd.Reader(memory(window([3, 3])), platform="nds", game_id="C32J", data={"tbl": TBL}) as r:
        r.load(bundle(SCRIPT), SCRIPT.name)
        r.picture(256, 192)
        for f in range(1, 9):
            r.frame(f)
            lays += [e for kind, e in r.take() if kind == "layout"]
    assert lays == []
