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
ONE, TWO, THREE = "そらが　あおい。", "うみが　ひろい。", "かぜ。"


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page: str, length: int, typed: int, build: int = 0x0E23BA8E):
    raw = page.encode("shift_jis") + b"\0"
    counters = struct.pack("<H", length) + bytes(TYPED - LENGTH - 2) + struct.pack("<H", typed)
    return sparse({0x08804108: struct.pack("<I", build), 0x08880000: struct.pack("<I", 0x3C1208E1),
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


def typing(page, start, length):
    """The page's counters as a line types: from what was drawn before up to the page's new length."""
    return [memory(page, length, k) for k in range(start, length)] + [memory(page, length, length)] * 5


# The counters run over the whole page: one row break (1), ONE (8 and its row break, 9), then the press (1) and TWO.
FIRST = "%N" + ONE + "%K%N"
BOTH = FIRST + TWO + "%K"


def opening():
    return [memory("", 0, 0)] * 3 + [memory("%N", 1, 1)] * 3 + [memory(FIRST, 10, 1)] * 2 + typing(FIRST, 1, 10)


def test_each_sentence_is_said_once_its_typing_reaches_the_pages_length():
    moments = opening() + [memory(FIRST, 11, 11)] * 4 + [memory(BOTH, 20, 11)] * 2 + typing(BOTH, 11, 20)
    said = run(moments)
    assert [t for _, t in said] == [ONE, TWO]
    assert said[1][0] > len(moments) - 6           # at the end of the second line's typing


def test_the_length_a_press_grows_by_one_says_nothing():
    """A press moves the length on by one past what was met: the second sentence, added a frame later, waits for
    its own typing."""
    moments = opening() + [memory(FIRST, 11, 11)] * 4 + [memory(BOTH, 11, 11)] * 3 + [memory(BOTH, 20, 11)] * 3
    assert [t for _, t in run(moments)] == [ONE]


def test_a_line_a_press_finishes_at_once_is_said():
    moments = opening() + [memory(FIRST, 11, 11)] * 4 + [memory(BOTH, 20, 20)] * 5
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_a_new_page_starts_the_counters_over():
    page = TWO + "%K%P"
    moments = opening() + [memory("", 0, 0)] * 3 + [memory(page, 9, 0)] * 2 + typing(page, 0, 9)
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_nothing_is_said_while_the_counters_are_at_nothing():
    page = TWO + "%K%P"
    moments = opening() + [memory("", 0, 0)] * 3 + [memory(page, 0, 0)] * 4
    assert [t for _, t in run(moments)] == [ONE]


def test_a_new_page_whose_counters_never_showed_nothing_is_said():
    """The counters can go from the last page's to the new one's in a frame: the new page in the buffer is enough
    to count again, though its length is the last one met grown by one."""
    page = "%N" + TWO + "%K%P"
    moments = opening() + [memory(page, 11, 11)] * 6
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_a_sentence_with_a_pause_inside_is_said_whole_once_it_ends():
    part = FIRST + "うみが%O030"
    moments = opening() + [memory(FIRST, 11, 11)] * 4 + [memory(part, 14, 11)] * 2 + typing(part, 11, 14) \
        + [memory(BOTH, 20, 14)] * 2 + typing(BOTH, 14, 20)
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_a_meeting_before_the_buffer_has_the_sentence_waits_for_it():
    moments = opening() + [memory(FIRST, 11, 11)] * 4 + [memory(FIRST, 20, 20)] * 3 + [memory(BOTH, 20, 20)] * 4
    assert [t for _, t in run(moments)] == [ONE, TWO]


def test_what_the_page_holds_at_the_first_look_is_taken_as_said():
    moments = [memory(BOTH, 20, 20)] * 4 + [memory(BOTH + THREE + "%K", 24, 20)] * 2 \
        + typing(BOTH + THREE + "%K", 20, 24)
    assert [t for _, t in run(moments)] == [THREE]


def test_a_spoken_sentence_gives_its_speaker():
    page = "【たろう】" + TWO + "%K%P"
    moments = [memory("", 0, 0)] * 3 + [memory(page, 9, 0)] * 2 + typing(page, 0, 9)
    with rd.Reader(moments[0], platform="psp", game_id="ULJM05603") as r:
        r.load(bundle(ROOT / "games/psp/ULJM05603.lua"), "ULJM05603.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += r.take("text")
    assert [(e["speaker"], e["text"]) for e in said] == [("たろう", TWO)]


def test_another_build_is_refused():
    with pytest.raises(rd.ScriptError, match="another build"):
        run([memory("", 0, 0, build=0)])
