"""My Merry May's script (games/psp/ULJM05603.lua) on made-up memory. The lines are written for the test."""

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
PAGE, LENGTH, TYPED = 0x08A49B5C, 0x08A492EA, 0x08A492F2
ONE, TWO = "そらが　あおい。", "うみが　ひろい。"


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page: str, length: int, typed: int):
    raw = page.encode("shift_jis") + b"\0"
    counters = struct.pack("<H", length) + bytes(TYPED - LENGTH - 2) + struct.pack("<H", typed)
    return sparse({0x08804108: struct.pack("<I", 0x0E23BA8E), 0x08880000: struct.pack("<I", 0x3C1208E1),
                   PAGE: raw + bytes(64), LENGTH: counters})


def run(moments):
    with rd.Reader(moments[0], platform="psp", game_id="ULJM05603") as r:
        r.load(bundle(ROOT / "games/psp/ULJM05603.lua"), "ULJM05603.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [(frame, e["text"]) for e in r.take("text")]
    return said


def typing(page, length):
    return [memory(page, length, k) for k in range(1, length)] + [memory(page, length, length)] * 5


def test_each_sentence_is_said_once_typed_out():
    first = ONE + "%K%N"
    both = first + TWO + "%K"
    moments = [memory("", 0, 0)] * 3 + [memory(first, 8, 0)] * 2 + typing(first, 8) \
        + [memory(both, 8, 0)] * 2 + typing(both, 8)
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_counters_that_part_and_meet_again_at_a_lines_end_count_once():
    """At a line's end the counters meet, the length grows by one for a frame or two, and they meet again: the
    second sentence is said only when its own line has typed out."""
    first = ONE + "%K%N"
    both = first + TWO + "%K"
    moments = [memory("", 0, 0)] * 3 + [memory(first, 8, 0)] * 2 + typing(first, 8) + [memory(both, 9, 8)] * 2 \
        + [memory(both, 9, 9)] * 6 + [memory(both, 0, 0)] + typing(both, 8)
    said = run(moments)
    assert [t for _, t in said] == [ONE, TWO]
    assert said[1][0] > len(moments) - 6           # at the end of the second line's typing


def test_a_line_a_press_finishes_at_once_is_said():
    first = ONE + "%K%N"
    both = first + TWO + "%K"
    moments = [memory("", 0, 0)] * 3 + [memory(first, 8, 0)] * 2 + typing(first, 8) \
        + [memory(both, 0, 0)] + [memory(both, 8, 8)] * 5
    assert [t for _, t in run(moments)] == [ONE, TWO]
