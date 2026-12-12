"""Shining Force's script (games/md/G-5512.lua): the font's one picture for カ and 力 is read by what stands beside it.
The pictures and the rows are made up for the test."""

import hashlib
import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle
from yomikata.romfont import text_hash

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
BLANK = 1664


def picture(character):
    """A made-up picture 7 pixels wide, 16 rows of a byte; カ and 力 share one."""
    rows = bytearray(16)
    rows[2:13] = hashlib.sha256(character.replace("力", "カ").encode()).digest()[:11]
    rows[2] = rows[12] = 0xFE                # full rows, so that every column has ink and the row is a whole one
    return bytes(b & 0xFE for b in rows)


def tiles(rows):
    """Two tiles, one over the other, 4 bits a pixel: ink 1 on the window's colour 13."""
    return b"".join(bytes((1 if b >> (7 - x) & 1 else 13) << 4 | (1 if b >> (6 - x) & 1 else 13) for x in range(0, 8, 2))
                    for b in rows)


def said(*lines):
    vram = bytearray(0x10000)
    vram[32 * BLANK:32 * BLANK + 32] = b"\xdd" * 32
    letters = sorted(set("".join(lines)) - {"　"})
    for k, letter in enumerate(letters):
        vram[32 * (BLANK + 1 + 2 * k):32 * (BLANK + 3 + 2 * k)] = tiles(picture(letter))
    across = max(sum(2 if c == "　" else 1 for c in line) for line in lines)
    for y, line in enumerate(lines):
        cells = []
        for c in line:
            cells += [None, None] if c == "　" else [BLANK + 1 + 2 * letters.index(c)]
        cells += [None] * (across - len(cells))
        for x, tile in enumerate(cells):
            for half in (0, 1):
                struct.pack_into(">H", vram, 0xC000 + 2 * (64 * (2 * y + half) + x), BLANK if tile is None else tile + half)
    glyphs = "# widths 7\n" + "".join(f"{text_hash(picture(c)).upper()}={c}\n" for c in {*letters, "カ"} - {"力"})
    header = {0x01000180: b"GM G-5512   00\x53\x75"}

    def read(address, size):
        for start, data in header.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    with rd.Reader(read, platform="md", game_id="G-5512", data={"glyphs": glyphs.encode()},
                   regions={"vram": bytes(vram)}) as r:
        r.load(bundle(ROOT / "games/md/G-5512.lua"), "G-5512.lua")
        out = []
        for frame in range(1, 60):
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
        return out


@pytest.mark.parametrize("line", ["カモメ", "ミカン", "スカーフ", "イカ", "そらの力だ", "力は力", "イカ　力もち"])
def test_the_shared_picture_is_read_by_its_neighbours(line):
    assert said(line) == [line]


def test_a_neighbour_on_another_row_does_not_count():
    assert said("ミ", "力だ") == ["ミ\n力だ"]
