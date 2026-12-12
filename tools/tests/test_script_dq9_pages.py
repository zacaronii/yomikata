"""Dragon Quest IX's script (games/nds/YDQJ.lua): every page of a talk of several pages, the one up told by where
the window's copy of the message has got to. Made-up memory; the lines are written for the test."""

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
PAGE, COPY, AT, UP = 0x02118F44, 0x02117CC4, 0x02114FB4, 0x02114FCC
FIRST, SECOND = "「やまは　たかい。", "「かわは　ながい。"
TALK = (FIRST + "<PAGE>" + SECOND).encode("shift_jis") + b"\0"
# The window's copy: the first page, its end (\r 0xFF), the second page.
TYPED = FIRST.encode("shift_jis") + b"\r\xff" + SECOND.encode("shift_jis") + b"\x01\xff\0"
SECOND_AT = COPY + len(FIRST.encode("shift_jis")) + 2


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page_at, buffer=TALK, up=9):
    return sparse({0x023FFE00: b"DRAGONQUEST9YDQJ", PAGE: buffer + bytes(40), COPY: TYPED + bytes(40),
                   AT: struct.pack("<I", page_at) + bytes(UP - AT - 4) + struct.pack("<I", up)})


def run(moments):
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def test_each_page_is_said_as_it_comes_up():
    moments = [memory(0, buffer=b"\0")] * 3 + [memory(COPY)] * 120 + [memory(SECOND_AT)] * 120
    assert run(moments) == [FIRST, SECOND]


def test_the_next_page_waits_to_type_out():
    """The buffer has stood long, but the second page has only just come up: it isn't said until it has stood."""
    moments = [memory(0, buffer=b"\0")] * 3 + [memory(COPY)] * 120 + [memory(SECOND_AT)] * 20
    assert run(moments) == [FIRST]


def test_a_place_outside_the_copy_is_the_first_page():
    moments = [memory(0, buffer=b"\0")] * 3 + [memory(0x02000000)] * 120
    assert run(moments) == [FIRST]


def test_a_page_whose_window_has_closed_is_not_said():
    """The second page went on before it had stood: the buffer keeps it, the window is down, nothing is said."""
    moments = [memory(0, buffer=b"\0")] * 3 + [memory(COPY)] * 120 + [memory(SECOND_AT)] * 20 \
        + [memory(SECOND_AT, up=0)] * 120
    assert run(moments) == [FIRST]
