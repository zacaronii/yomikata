"""Vagrant Story's script (games/ps1/SLPS-02377.lua) on made-up memory. The table and the lines are written for
the test."""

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
BUBBLES, STRING = 0x800F65D0, 0x80110000
TABLE = "003E=あ\n003F=い\n0040=う\n0026=。\n01A8=空\n02A5=海\n".encode()
# あい (a row) う海空。: 0xEE 0x04 is glyph 0x1A8, 0xEF 0x01 glyph 0x2A5; 0xFB 0x30 who speaks (no picture)
CODES = bytes([0xFB, 0x30, 0x3E, 0x3F, 0xE8, 0x40, 0xEF, 0x01, 0xEE, 0x04, 0x26, 0xE7])


def memory(shown=11, done=True, build=True):
    chunks = {BUBBLES - 5: bytes([0x42 if done else 0x02, 0, 0, 0, 0]) + struct.pack("<I", STRING) + bytes(16)
              + bytes([shown]), STRING: CODES}
    if build:
        chunks[0x80012000] = struct.pack("<I", 0x27BD0018)
        chunks[0x80018000] = struct.pack("<I", 0xA4A0FF8E)

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments):
    with rd.Reader(moments[0], platform="ps1", game_id="SLPS-02377", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-02377.lua"), "SLPS-02377.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def test_a_bubble_is_said_once_it_has_typed_out_and_stood():
    assert run([memory(done=False)] * 20 + [memory()] * 20) == ["あい\nう海空。"]


def test_a_bubble_not_up_is_not_said():
    assert run([memory(shown=0)] * 20) == []


def test_another_build_is_refused():
    with rd.Reader(memory(build=False), platform="ps1", game_id="SLPS-02377", data={"tbl": TABLE}) as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/ps1/SLPS-02377.lua"))
