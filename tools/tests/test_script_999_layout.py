"""999's layout (games/nds/BSKJ.lua): each window keeps its pen 0x2B0 bytes before its segment word, with the x after
each character drawn on the pen's row; the script keeps each row as it types and takes a piece's cells back from the
pen. Invented text."""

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
NARRATION, TALK, SEG = 0x02209790, 0x0227B670, 0x021E0000
WAIT = b"\x87\x52"


def memory(window, seg, shown, pen=None, row=(), up=True, place=(8, 8)):
    """One window with a segment, the count of its pieces shown, its pen (x, y) and the x after each character of
    its row, and whether it's up."""
    t = window - 0x2B0
    x, y = pen if pen else (0, 0)
    chunks = {0x023FFE00: b"KYOKUGEN999\0BSKJ", NARRATION: struct.pack("<I", 0), TALK: struct.pack("<I", 0),
              SEG: seg + b"\0" + bytes(16), 0x020D4E80: bytes([0x2C if up else 0x63])}
    chunks[window] = struct.pack("<I", SEG) + bytes(0x5C) + struct.pack("<I", shown)
    chunks[window - 0x250] = struct.pack("<H", 3 if up else 0)
    chunks[t - 0x48] = struct.pack("<hhhh", place[0], 0, place[1], 0) + struct.pack("<HHHH", 240, 0, 168, 0) + \
        struct.pack("<H", 15) + bytes(0x48 - 0x12 - 0x14) + struct.pack("<HH", x, y) + bytes(0x10)
    chunks[t] = struct.pack(f"<{1 + 40}H", x, *(list(row) + [0] * (40 - len(row))))

    def read(address, size):
        for start, data in sorted(chunks.items(), key=lambda kv: -kv[0]):
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="BSKJ") as r:
        r.load(bundle(ROOT / "games/nds/BSKJ.lua"), "BSKJ.lua")
        r.picture(256, 384)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


SEG_ONE = "そら".encode("cp932") + WAIT + "うみ".encode("cp932") + b"\x81\xa5"


def test_a_piece_on_one_row_is_laid_out_from_the_pens_row():
    m = lambda shown, pen=None, row=(): memory(NARRATION, SEG_ONE, shown, pen, row)
    texts, lays = run([m(0), m(1), m(1, (12, 0), [12]), m(1, (24, 0), [12, 24]), m(1, (24, 0), [12, 24]),
                       m(1, (24, 0), [12, 24])])
    assert [(t["text"], t["window"]) for t in texts] == [("そら", "narration")]
    (lay,) = lays
    assert lay["window"] == "narration"
    assert lay["glyphs"] == [[8, 200, 12, 15], [20, 200, 12, 15]]   # the bottom screen begins at 192
    assert lay["box"] == [8, 200, 24, 15]
    assert lay["space"] == [256, 384]


def test_a_piece_over_two_rows_takes_the_row_kept_as_it_typed():
    seg = "あいう".encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None, row=(): memory(NARRATION, seg, shown, pen, row)
    texts, lays = run([m(0), m(1), m(1, (12, 0), [12]), m(1, (23, 0), [12, 23]),
                       m(1, (12, 15), [12, 23]), m(1, (12, 15), [12, 23]), m(1, (12, 15), [12, 23])])
    assert [t["text"] for t in texts] == ["あいう"]
    (lay,) = lays
    assert lay["glyphs"] == [[8, 200, 12, 15], [20, 200, 11, 15], [8, 215, 12, 15]]


def test_a_piece_drawn_whole_at_once_gets_no_layout():
    seg = "あいう".encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None, row=(): memory(NARRATION, seg, shown, pen, row)
    texts, lays = run([m(0), m(1), m(1, (12, 15), [12]), m(1, (12, 15), [12]), m(1, (12, 15), [12])])
    assert len(texts) == 1
    assert lays == []                       # the first row was never seen: its cells aren't known


def test_the_talk_window_put_away_closes_its_layout():
    m = lambda shown, pen=None, row=(), up=True: memory(TALK, SEG_ONE, shown, pen, row, up, place=(8, 152))
    texts, lays = run([m(0), m(1), m(1, (12, 0), [12]), m(1, (24, 0), [12, 24]), m(1, (24, 0), [12, 24]),
                       m(1, (24, 0), [12, 24]), m(1, (24, 0), [12, 24], up=False)])
    assert [t["window"] for t in texts] == ["talk"]
    assert [lay.get("glyphs") for lay in lays] == [[[8, 152, 12, 15], [20, 152, 12, 15]], None]
