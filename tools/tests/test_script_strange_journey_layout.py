"""Strange Journey's layout (games/nds/BMTJ.lua): the page is drawn on the top screen on a grid, a character 11 dots
across and a row 13 down from (22, 147), and the script walks the said page the same way. Invented text."""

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
THERE, OBJECT, MESSAGE = 0x02151AAC, 0x02200000, 0x02210000
TABLE = "0100=そ\n0200=ら\n0300=う\n0400=み\n0500=　\n".encode()
# A speaker, そら / a blank and うみ on the next row, the page's end; then うみ and the end of the next page.
WORDS = [0x801E, 7, 1, 2, 0x8001, 5, 3, 4, 0x8002, 3, 4, 0x8002, 0]


def memory(starts, ends, live=True):
    window = bytearray(0x140)
    struct.pack_into("<5I", window, 0x114, MESSAGE, ends, len(WORDS), starts, ends)
    chunks = {0x023FFE00: b"MGTNDS" + bytes(6) + b"BMTJ", MESSAGE: struct.pack(f"<{len(WORDS)}H", *WORDS),
              OBJECT: bytes(window), THERE: struct.pack("<I", OBJECT if live else 0)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments, picture=(256, 384)):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="BMTJ", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/nds/BMTJ.lua"), "BMTJ.lua")
        r.picture(*picture)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


START = [memory(0, 1)]  # the page there when the script starts is taken as said


def test_a_said_page_is_laid_out_cell_by_cell():
    texts, lays = run(START + [memory(0, 9)] * 4)
    assert [(t["text"], t["window"]) for t in texts] == [("そら\n　うみ", "message")]
    (lay,) = lays
    assert lay["window"] == "message"
    assert lay["glyphs"] == [[22, 147, 11, 13], [33, 147, 11, 13], None, None, [33, 160, 11, 13], [44, 160, 11, 13]]
    assert lay["box"] == [22, 147, 33, 26]
    assert lay["space"] == [256, 384]


def test_the_next_page_takes_its_place_and_a_closed_window_ends_it():
    texts, lays = run(START + [memory(0, 9)] * 4 + [memory(9, 12)] * 4 + [memory(9, 12, live=False)])
    assert [t["text"] for t in texts] == ["そら\n　うみ", "うみ"]
    assert [lay.get("glyphs") for lay in lays] == [
        [[22, 147, 11, 13], [33, 147, 11, 13], None, None, [33, 160, 11, 13], [44, 160, 11, 13]],
        None,                                           # closed as the page changes
        [[22, 147, 11, 13], [33, 147, 11, 13]],
        None]                                           # and as the window's object goes


def test_no_layout_on_another_picture():
    texts, lays = run(START + [memory(0, 9)] * 4, picture=(256, 192))
    assert len(texts) == 1
    assert lays == []
