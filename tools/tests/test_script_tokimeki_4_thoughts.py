"""Tokimeki Memorial 4 (games/psp/NPJH50127.lua): a thought is said in （ ）, as the window draws it, speech in 「 」.
The lines are written for the test."""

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


def memory(page, thought):
    line = page.encode("cp932") + b"\0"
    chunks = {0x08804100: struct.pack("<I", 0x03200008), 0x08900000: struct.pack("<I", 0x8C430004),
              0x08850270: struct.pack("<I", 0x27BDFE60), 0x0915BE94: struct.pack("<I", thought), 0x0915C3D8: line,
              0x09FBF80C: "だれか".encode("cp932") + b"\0", 0x09FBF82C: line,
              0x0919E254: struct.pack("<II", len(page), len(page))}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def test_a_thought_is_said_in_its_own_brackets():
    said = []
    with rd.Reader(memory("そらだ", 0), platform="psp", game_id="NPJH50127") as r:
        r.load(bundle(ROOT / "games/psp/NPJH50127.lua"), "NPJH50127.lua")
        for frame, read in enumerate([memory("そらだ", 0)] * 8 + [memory("うみかな", 1)] * 8 + [memory("やまだ", 0)] * 8, 1):
            r.read = read
            r.frame(frame)
            said += [(e["speaker"], e["text"]) for e in r.take("text")]
    assert said == [("だれか", "だれか「そらだ」"), ("だれか", "だれか（うみかな）"), ("だれか", "だれか「やまだ」")]


@pytest.mark.parametrize("game", ["SLPM-66445", "SLPM-66978"])
def test_personas_closing_quote_is_as_drawn(game):
    lines = (ROOT / f"games/ps2/{game}.tbl").read_text(encoding="utf-8").splitlines()
    assert "8082=”" in lines and "829F=“" in lines
