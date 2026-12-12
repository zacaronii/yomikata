"""Devil Survivor 2's script (games/nds/TDVJ.lua): the game's own code for "！？" in one cell (0x8240) is read as the
two characters, and only where it is a whole character. The lines are written for the test."""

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
WINDOW, OBJECT, NAME, LINE = 0x021B272C, 0x02200000, 0x02201000, 0x02202000


def said(line):
    window = bytearray(0x100)
    window[0x94] = 10
    struct.pack_into("<II", window, 0xA8, NAME, LINE)
    chunks = {0x023FFE00: b"D_SURVIVOR2\0TDVJ", WINDOW: struct.pack("<I", OBJECT), OBJECT: bytes(window),
              NAME: "たろ".encode("cp932") + bytes(32), LINE: line + bytes(600)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    with rd.Reader(read, platform="nds", game_id="TDVJ") as r:
        r.load(bundle(ROOT / "games/nds/TDVJ.lua"), "TDVJ.lua")
        out = []
        for frame in range(1, 40):
            r.frame(frame)
            out += [(e["speaker"], e["text"]) for e in r.take("text")]
        return out


def test_the_games_own_mark_is_read_as_its_two_characters():
    sj = lambda t: t.encode("cp932")                                         # noqa: E731
    assert said(sj("<c=01>そらだ") + b"\x82\x40" + sj("<br>うみも") + b"\x82\x40") == [("たろ", "そらだ！？\nうみも！？")]


def test_its_bytes_across_two_characters_are_left_alone():
    """A character ending in 0x82 before an @: the same two bytes, but not the mark."""
    across = b"\x83\x82" + b"@"                                              # モ, then @
    assert said(across + "だ".encode("cp932")) == [("たろ", "モ@だ")]
