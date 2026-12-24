"""Dunamis 15's script (games/psp/ULJM06119.lua) on made-up memory. The lines are written for the test."""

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
WIDGET_VT, STRING_VT, STRING_TAG, INT_TAG, NULL_TAG = 0x0897CFA8, 0x0897DC08, 0x08000010, 0x05000002, 0x01000001
HEAP = 0x08A00000
ONE, TWO = "「そらが、あおい」", "「うみが、ひろい」"


class Memory:
    """User memory with the build's words and a block of heap holding widgets and strings."""

    def __init__(self, build=0x27BDFFE0):
        code = bytearray(0x104)
        struct.pack_into("<I", code, 0, build)
        struct.pack_into("<I", code, 0x100, 0x24590000)
        self.code, self.heap = bytes(code), bytearray(0x40000)

    def put(self, at, data):
        self.heap[at - HEAP:at - HEAP + len(data)] = data

    def widget(self, at, size, string_at=None):
        w = bytearray(0xA0)
        struct.pack_into("<I", w, 0, WIDGET_VT)
        struct.pack_into("<IIII", w, 0x7C, INT_TAG, size[0], INT_TAG, size[1])
        struct.pack_into("<II", w, 0x8C, STRING_TAG if string_at else NULL_TAG, string_at or 0)
        self.put(at, w)

    def string(self, at, line):
        raw = line.encode("utf-8")
        self.put(at, struct.pack("<I", STRING_VT) + bytes(0x10) + struct.pack("<I", len(raw)) + bytes(4) + raw + b"\0")

    def snapshot(self):
        code, heap = self.code, bytes(self.heap)

        def read(address, size):
            for start, data in ((0x08804000, code), (HEAP, heap)):
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read


def run(moments, frames_each=4):
    with rd.Reader(moments[0], platform="psp", game_id="ULJM06119") as r:
        r.load(bundle(ROOT / "games/psp/ULJM06119.lua"), "ULJM06119.lua")
        said, frame = [], 0
        for read in moments:
            read, times = read if isinstance(read, tuple) else (read, frames_each)
            r.read = read
            for _ in range(times):
                frame += 1
                r.frame(frame)
                said += [(e["text"], e.get("speaker") or None) for e in r.take("text")]
    return said


def scene(line, name=None, line_at=0x08A10000, string_at=0x08A20000, name_at=0x08A10400, name_string=0x08A20400,
          other=True):
    m = Memory()
    if other:  # a widget of the same class and another size, holding a string: never read as the line
        m.widget(0x08A00200, (300, 40), 0x08A20800)
        m.string(0x08A20800, "「ちがう」")
    m.widget(line_at, (460, 80), string_at if line is not None else None)
    if line is not None:
        m.string(string_at, line)
    m.widget(name_at, (115, 26), name_string if name else None)
    if name:
        m.string(name_string, name)
    return m.snapshot()


def test_a_line_is_said_once_with_its_speaker():
    assert run([scene(ONE, "なまえ")] * 3) == [(ONE, "なまえ")]


def test_no_speaker_when_the_name_window_holds_none():
    assert run([scene(ONE)] * 2) == [(ONE, None)]


def test_each_new_line_is_said():
    assert run([scene(ONE), scene(TWO, string_at=0x08A20200)]) == [(ONE, None), (TWO, None)]


def test_new_text_where_the_last_string_was_is_said():
    # The game can make the next line's string in the place the last one was freed from.
    assert run([scene(ONE), scene(TWO)]) == [(ONE, None), (TWO, None)]


def test_a_line_standing_less_than_two_frames_is_not_said():
    # Seen on two frames, it stood for one: a string the game was still filling in.
    moments = [scene(ONE)] * 3 + [(scene(TWO, string_at=0x08A20200), 2)] + [scene(ONE)] * 3
    assert run(moments, frames_each=1) == [(ONE, None)]


def test_a_name_of_marks_alone_is_no_speaker():
    assert run([scene(ONE, "%0#ffffffff;")] * 2) == [(ONE, None)]


def test_a_name_window_moved_is_found_again():
    moved = scene(TWO, "べつ", string_at=0x08A20200, name_at=0x08A30400, name_string=0x08A20600)
    assert run([scene(ONE, "なまえ"), moved]) == [(ONE, "なまえ"), (TWO, "べつ")]


def test_a_window_moved_is_found_again():
    said = run([scene(ONE), scene(TWO, line_at=0x08A30000, string_at=0x08A20200)])
    assert said == [(ONE, None), (TWO, None)]


def test_only_the_460_by_80_window_is_read():
    assert run([scene(None)] * 3) == []


def test_furigana_colours_and_marks_are_taken_out():
    line = "「[よる]夜の%0#ff8080ff;うみ%0#ffffffff;\\kは、[しず]静か」"
    assert run([scene(line)] * 2) == [("「夜のうみは、静か」", None)]


def test_rows_are_kept():
    assert run([scene("「そらが、\nあおい」")] * 2) == [("「そらが、\nあおい」", None)]


def test_a_state_loaded_says_the_line_again():
    with rd.Reader(scene(ONE), platform="psp", game_id="ULJM06119") as r:
        r.load(bundle(ROOT / "games/psp/ULJM06119.lua"), "ULJM06119.lua")
        for f in range(1, 4):
            r.frame(f)
        first = [e["text"] for e in r.take("text")]
        r.state_loaded()
        for f in range(4, 7):
            r.frame(f)
        assert first == [ONE] and [e["text"] for e in r.take("text")] == [ONE]


def test_another_build_is_refused():
    m = Memory(build=0x27BDFFD0)
    with rd.Reader(m.snapshot(), platform="psp", game_id="ULJM06119") as r:
        with pytest.raises(rd.ScriptError):
            r.load(bundle(ROOT / "games/psp/ULJM06119.lua"), "ULJM06119.lua")
