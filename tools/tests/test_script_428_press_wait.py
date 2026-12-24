"""428's script (games/psp/ULJS00219.lua) says a page only once the script's place (PC) has stood STAND frames just past
a press's wait (0x1E 0x00) or a page's end (0x1F 0x00): not while it types, not at a timed wait (where a scene's first
lines wait while the window is still hidden), not at a label. The lines are written for the test."""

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
BASE, HOLDER = 0x08B73000, 0x08912340
ROW_WAIT, PAGE_ENDS = b"\x02\x1b\x00\x1e\x00", b"\x02\x1f\x00"
TIMED = b"\x2d\x04\x00\x00\x00\x5a"


def sj(t):
    return t.encode("shift_jis")


def run(scripts):
    """Plays `scripts` (one per frame, the last kept), each read up to PC; gives (frame, text) said."""
    def memory(script):
        script = b"\0" * 0x20 + b"K01A_0010_0010\0" + script
        heap = bytearray(0x200000)
        found = struct.pack("<4I", 0, 0x00318280, 0, 1) + struct.pack("<II", 7, BASE + 0x1000 + len(script))
        heap[HOLDER - 0x08800000:HOLDER - 0x08800000 + len(found)] = found
        struct.pack_into("<I", heap, 0x44000, 0x46010001)
        struct.pack_into("<I", heap, 0x104000, 0x0E21EB91)
        chunks = {0x08800000: bytes(heap), BASE: b"\0" * 0x1000 + script}

        def read(address, size):
            for start, data in chunks.items():
                if start <= address < start + len(data):
                    return data[address - start:address - start + size]
            return b""
        return read

    out = []
    with rd.Reader(memory(scripts[0]), platform="psp", game_id="ULJS00219") as r:
        r.load(bundle(ROOT / "games/psp/ULJS00219.lua"), "ULJS00219.lua")
        for frame in range(1, len(scripts) + 20):
            r.read = memory(scripts[min(frame - 1, len(scripts) - 1)])
            r.frame(frame)
            out += [(frame, e["text"]) for e in r.take("text")]
    return out


def typed(script, start):
    """The script as it types from byte `start`: two bytes a frame."""
    return [script[:n] for n in range(start, len(script), 2)] + [script]


def test_said_four_frames_after_pc_stops_at_a_rows_wait():
    script = b"\x01" + sj("あおいそら") + ROW_WAIT
    frames = typed(script, 1)
    said = run(frames)
    assert said == [(len(frames) + 3, "あおいそら")]


def test_a_pages_end_is_a_press_wait_too():
    said = run([b"\x01" + sj("うみ") + b"\x02\x1b\x00" + b"\x01" + sj("やま") + PAGE_ENDS])
    assert said == [(5, "うみ\nやま")]  # the object found on the second frame, then four standing


def test_rows_kept_after_a_press_are_said_again_with_the_new_row():
    first = b"\x01" + sj("うみ") + ROW_WAIT
    second = first + b"\x01" + sj("やま") + ROW_WAIT
    said = run([first] * 10 + [second])
    assert [t for _, t in said] == ["うみ", "うみ\nやま"]


def test_not_said_at_a_timed_wait_where_the_window_is_hidden():
    # a new page's first line, then a timed wait (the scene fading in): PC stands long, nothing is said
    script = b"\x01" + sj("まえ") + PAGE_ENDS + b"\x01" + sj("つぎ") + b"\x02" + TIMED
    assert run([script] * 60) == []


def test_a_press_wait_after_a_lines_text_is_one():
    # the line goes on after the press (or the page ends): what stands is said, and again with what follows
    first = b"\x01" + sj("いま、") + b"\x02\x1e\x00"
    second = first + b"\x01" + sj("そら") + ROW_WAIT
    assert [t for _, t in run([first] * 10 + [second])] == ["いま、", "いま、そら"]


def test_a_pages_end_after_other_commands_is_one():
    script = b"\x01" + sj("うみ") + b"\x02\x18\x00\x25\x00\x04\x00\x10\x00\x1f\x00"
    assert [t for _, t in run([script] * 30)] == ["うみ"]


def test_not_said_at_a_label():
    # the title's menu: PC at a label past the last page, nothing said however long it stands
    script = b"\x01" + sj("まえ") + ROW_WAIT + b"\x01" + sj("うみ") + b"\x02\x1b\x00K01A_RESTART\x00"
    assert [t for _, t in run([script] * 60)] == []


def test_a_short_stop_while_typing_is_not_said():
    # PC at a press's wait for fewer than four frames, then moving again: nothing until it stands
    stop = b"\x01" + sj("うみ") + ROW_WAIT
    moved = stop + b"\x01"
    assert run([stop] * 3 + [moved] * 30) == []
