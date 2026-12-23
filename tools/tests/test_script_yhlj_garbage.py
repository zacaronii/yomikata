"""Time Hollow's script (games/nds/YHLJ.lua) on made-up memory: what the page's place holds while a state loads
(control bytes, half-width kana, a lead byte without its trail) isn't said; the page after it is. The lines are
written for the test."""

import os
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
PAGE = 0x0207DBC0


def memory(page: bytes):
    chunks = {0x023FFE00: b"TIMEHOLLOW\0\0YHLJ", PAGE: page + b"\0" * 16}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def said(moments):
    with rd.Reader(moments[0], platform="nds", game_id="YHLJ") as r:
        r.load(bundle(ROOT / "games/nds/YHLJ.lua"), "YHLJ.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
    return out


@pytest.mark.parametrize("junk", [b"\x83\x09", b"\xdc#", b"\xc0\xb1", b"\x88\x0a\x41"])
def test_what_the_place_holds_while_a_state_loads_is_not_said(junk):
    page = "（そらが<C1>あおい）\nきょうは　はれ".encode("shift_jis")
    moments = [memory(junk)] * 10 + [memory(page)] * 10
    assert said(moments) == ["（そらがあおい）\nきょうは　はれ"]


def test_a_page_with_letters_and_digits_is_said():
    page = "ＤＳ　の　Ver2 と 3人".encode("shift_jis")
    assert said([memory(page)] * 10) == ["ＤＳ　の　Ver2 と 3人"]
