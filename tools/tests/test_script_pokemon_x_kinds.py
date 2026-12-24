"""Pocket Monsters X (games/3ds/CTR-P-EKJA.lua, lib/pokemon3ds.lua): the talk window's page is in a heap block
whose header begins 0x5544; two kinds are known, by the block's size and the word 16 bytes in: 0x220 with
0x10C (the opening's window) and 0x420 with 0x119 (the talk window in the house). Any other pair isn't a window.
Invented text."""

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

FIRST = 0x1AAA1560
STILL = 150


def memory(size: int, kind: int, page: str):
    header = struct.pack("<IIII I", 0x5544, size, 0, 0, kind).ljust(0x30, b"\0")
    block = header + page.encode("utf-16-le") + b"\0\0"
    return sparse({0x1B7CC670: b"h0VRqB2YEgq39zvO", FIRST: block.ljust(0x500, b"\0")})


def said(size: int, kind: int, page: str):
    with rd.Reader(memory(size, kind, page), platform="3ds", game_id="CTR-P-EKJA") as r:
        r.load(bundle(ROOT / "games/3ds/CTR-P-EKJA.lua"), "CTR-P-EKJA.lua")
        for frame in range(1, STILL + 3):
            r.frame(frame)
        return [e["text"] for kind_, e in r.take() if kind_ == "text"]


def test_the_houses_talk_window_0x420_0x119_is_read():
    assert said(0x420, 0x119, "きょうは\nいいてんき") == ["きょうはいいてんき"]


def test_the_openings_window_0x220_0x10c_is_still_read():
    assert said(0x220, 0x10C, "きょうは") == ["きょうは"]


def test_a_block_with_another_pair_is_not_a_window():
    assert said(0x420, 0x10C, "きょうは") == []
    assert said(0x200, 0x119, "きょうは") == []
