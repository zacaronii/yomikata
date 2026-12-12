"""Two marks found wrong when the kept pictures were read again: Gyakuten Kenji 2's U+E050, whose next code is its
value and not text (games/nds/BXOJ.lua), and the drop of sweat in Yarudora Vol. 2 (games/ps1/SCPS-10056.lua). The
lines are written for the test."""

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


def said(platform, game, chunks, frames):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    with rd.Reader(read, platform=platform, game_id=game) as r:
        r.load(bundle(ROOT / f"games/{platform}/{game}.lua"), f"{game}.lua")
        out = []
        for frame in range(1, frames):
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
        return out


@pytest.mark.parametrize("page, text", [
    ("\ue050\x16\ue043そら\n\ue050$うみ\ue040", "そら\nうみ"),       # the value goes with its mark
    ("\ue042そら$うみ\ue040", "そら$うみ"),                           # a $ after no such mark is text
    ("\ue050\ue050そら", "そら"),                                    # a value that looks like the mark
])
def test_kenji_2_leaves_out_a_marks_value(page, text):
    window = page.encode("utf-16-le") + bytes(0x200)
    assert said("nds", "BXOJ", {0x023FFE00: b"GYAKUKEN2\0\0\0BXOJ", 0x020D928C: window}, 60) == [text]


def test_yarudora_2_gives_the_drop_of_sweat_and_the_heart_as_drawn():
    at, line = 0x80188A00, "「そらだ".encode("cp932") + b"\x81\xcb\x81\xb8" + "」".encode("cp932")
    word = lambda v: struct.pack("<I", v)                                    # noqa: E731
    chunks = {0x80013124: word(0x0C0049DD), 0x80038250: word(0x0C00CE59), 0x80121DE4: word(at),
              0x801FFE00: word(at + 2), 0x80094BD0: bytes(64 * 64), at: line + bytes(500)}
    assert said("ps1", "SCPS-10056", chunks, 10) == ["「そらだ\U0001f4a7\u2661」"]
