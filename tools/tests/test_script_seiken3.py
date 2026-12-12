"""Seiken Densetsu 3's script (games/sfc/SHVC-A3DJ.lua) on made-up memory: invented pictures for invented lines."""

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
HEADER = b"SeikenDensetsu3 " + bytes(12) + b"\x10\xE6\xEF\x19"


def glyph(n):
    """An invented 16x16 picture for character n: rows of two bytes, the first plane."""
    return bytes((n * 7 + y * 13) & 0xFF if y % 3 else n for y in range(32))


def page(rows, idle=True, open_=True):
    """Memory with the window's rows of characters (numbers), each a cell of its own from tile 0x100 on."""
    ram = bytearray(0x20000)
    vram = bytearray(0x10000)
    tile = 0x100
    for r, row in enumerate(rows):
        for c, n in enumerate(row):
            at = 0x3C00 + 2 * ((9 + 2 * r) * 32 + 1 + c)
            if n is None:
                struct.pack_into("<H", ram, at, 0x003F)
                continue
            struct.pack_into("<H", ram, at, 0x3000 | tile)
            struct.pack_into("<H", ram, at + 64, 0x3000 | (tile + 2))
            pic = glyph(n)
            for half in (0, 1):
                for y in range(8):
                    left, right = pic[2 * (8 * half + y)], pic[2 * (8 * half + y) + 1]
                    vram[(tile + 2 * half) * 16 + 2 * y] = left
                    vram[(tile + 2 * half + 1) * 16 + 2 * y] = right
            tile += 4
    ram[0x3146] = ram[0x314C] = 1 if open_ else 0
    ram[0x3082:0x3082 + 0x3E] = (b"\x20\x00" if idle else b"\x41\x00") * 0x1F

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0xC0FFC0 <= address < 0xC0FFC0 + len(HEADER):
            return HEADER[address - 0xC0FFC0:address - 0xC0FFC0 + size]
        return b""
    return read, bytes(vram)


CHARS = {1: "そ", 2: "ら", 3: "ロ", 4: "ー", 5: "国", 6: "　", 7: "メ"}
DICTIONARY = "".join(f"{text_hash(glyph(n)).upper()}={ch}\n" for n, ch in CHARS.items()).encode()


def run(moments):
    first_read, first_vram = moments[0]
    with rd.Reader(first_read, platform="sfc", game_id="SHVC-A3DJ", regions={"vram": first_vram},
                   data={"glyphs": DICTIONARY}) as r:
        r.load(bundle(ROOT / "games/sfc/SHVC-A3DJ.lua"), "SHVC-A3DJ.lua")
        said = []
        for frame, (read, vram) in enumerate(moments, 1):
            r.read = read
            r.regions["vram"] = vram
            r.frame(frame)
            said += [e["text"] for e in r.take() if e[0] == "text" for e in [e[1]]]
    return said


def test_a_page_is_read_by_its_pictures_once_it_stands():
    moments = [page([[1, 2]], idle=False)] * 50 + [page([[1, 2], [6, 7, 3, 4]])] * 40
    assert run(moments) == ["そら\nメロー"]


def test_a_look_alike_is_the_kanji_beside_a_kanji_and_stays_katakana_beside_katakana():
    moments = [page([[5, 3, 1], [7, 4, 2]])] * 40
    assert run(moments) == ["国口そ\nメーら"]


def test_nothing_is_said_while_the_window_is_shut_or_a_line_loads():
    assert run([page([[1, 2]], open_=False)] * 60 + [page([[1, 2]], idle=False)] * 60) == []


def test_another_build_is_refused():
    read, vram = page([[1]])
    with rd.Reader(lambda a, n: b"" if a >= 0xC00000 else read(a, n), platform="sfc", game_id="SHVC-A3DJ",
                   regions={"vram": vram}, data={"glyphs": DICTIONARY}) as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/sfc/SHVC-A3DJ.lua"))
