"""Chrono Trigger's layout (games/sfc/SHVC-ACTJ.lua): a page's characters boxed where they were drawn across the
window, at the height the scroll the game's HDMA table points the window at gives. Invented lines."""

import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/sfc/SHVC-ACTJ.lua"
TABLE = ROOT / "tables/sfc/SHVC-ACTJ.tbl"
CHECK = b"\x33\x2B\x0C\x32\x14\x21\x48\x25\xF4\x7D\x01\x90\x01"
TOP, BOTTOM, NONE = 0x14F8, 0x1500, 0x1508
PAIRS = struct.pack("<8H", 0, 0x0037, 0, 0xFFF1, 0, 0xFFBC, 0, 0xFF76)    # at 0x7F14F8: a top pair, a bottom one
CODE = {v: struct.unpack(">H", k)[0] for k, v in tbl.parse(TABLE.read_text(encoding="utf-8")).chars.items()}


def hdma(pair: int, start: int) -> bytes:
    """The window's HDMA table for the scrolls: lines down to the window, the window's 80 at `pair`, the rest."""
    return bytes([start, *struct.pack("<H", NONE), 80, *struct.pack("<H", pair), 60, *struct.pack("<H", NONE), 0])


def memory(window=0, at=0, x=8, code=0, pair=TOP, other=None):
    state = b"\0" + struct.pack("<I", 0xF70800 + at)[:3] + bytes([x]) + struct.pack("<H", code) + b"\x07\xa8\xf6\0"
    start = 8 if pair == TOP else 131
    chunks = {0x7E27EB: CHECK, 0x7E0129: bytes([window]), 0x7E0230: state, 0x7F14F8: PAIRS,
              0x7F0FD7: hdma(pair, start), 0x7F128F: hdma(other or pair, start)}

    def read(address, size):
        for begin, data in chunks.items():
            if begin <= address < begin + len(data):
                return data[address - begin:address - begin + size]
        return b""
    return read


def typed(lines, **where):
    """The frames of a page typed a character a frame, line by line (a new line at 32 after its indent), then
    waiting for a press."""
    frames, at, x = [memory(window=6, x=8, **where)], 0, 8
    for n, line in enumerate(lines):
        if n:
            x = 32
        for ch in line:
            at, x = at + 1, x + 12
            frames.append(memory(window=6, at=at, x=x, code=CODE[ch], **where))
    frames.append(memory(window=7, at=at, x=x, code=CODE[lines[-1][-1]], **where))
    return frames


def run(frames):
    data = {"tbl": TABLE.read_bytes()}
    with rd.Reader(frames[0], platform="sfc", game_id="SHVC-ACTJ", data=data) as r:
        r.load(bundle(SCRIPT), "SHVC-ACTJ.lua")
        events = []
        for n, read in enumerate(frames, 1):
            r.read = read
            r.frame(n)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def test_a_page_at_the_top_is_boxed_where_it_was_drawn():
    said, layouts = run(typed(["ねこ「あいう", "えお"], pair=TOP))
    assert [(e.get("speaker"), e["text"], e["window"]) for e in said] == [("ねこ", "「あいう\nえお", "message")]
    assert layouts[-1]["space"] == [256, 224] and layouts[-1]["box"] == [0, 13, 256, 64]
    assert layouts[-1]["glyphs"] == [[32, 17, 12, 12], [44, 17, 12, 12], [56, 17, 12, 12], [68, 17, 12, 12], None,
                                     [32, 33, 12, 12], [44, 33, 12, 12]]


def test_a_page_at_the_bottom_is_lower_by_the_bottom_scroll():
    said, layouts = run(typed(["あいうえ", "お"], pair=BOTTOM))
    assert layouts[-1]["box"] == [0, 136, 256, 64]
    assert layouts[-1]["glyphs"] == [[8, 140, 12, 12], [20, 140, 12, 12], [32, 140, 12, 12], [44, 140, 12, 12],
                                     None, [32, 156, 12, 12]]


def test_no_layout_while_the_tables_copies_differ_or_point_at_neither():
    for where in ({"pair": TOP, "other": BOTTOM}, {"pair": NONE}):
        said, layouts = run(typed(["あい"], **where))
        assert len(said) == 1 and layouts == []


def test_the_layout_closes_with_the_page():
    frames = typed(["あい"]) + [memory(window=9, x=8), memory(window=6, x=8)] + typed(["う"])[1:] + \
        [memory(window=13, x=20)]
    said, layouts = run(frames)
    assert [e["text"] for e in said] == ["あい", "う"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False, True]


def test_a_page_the_window_closes_on_without_a_wait_has_no_layout():
    frames = typed(["あい"])[:-1] + [memory(window=13, at=2, x=32, code=CODE["い"])]
    said, layouts = run(frames)
    assert [e["text"] for e in said] == ["あい"] and layouts == []
