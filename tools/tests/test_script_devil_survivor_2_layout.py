"""Devil Survivor 2's layout (games/nds/TDVJ.lua), the fixed fallback: the talk window's page on a grid, 13 dots a
character and 14 a row from (18, 336), only while the window object's word at +0x0C is 13. Invented text."""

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
OBJ, LINE, NAME = 0x02301000, 0x02245000, 0x02246000


def memory(line="", state=9, kind=13):
    parts = {0x023FFE00: b"D_SURVIVOR2\0TDVJ", 0x021B272C: struct.pack("<I", OBJ if line else 0)}
    if line:
        parts.update({OBJ: bytes(0x0C) + struct.pack("<H", kind), OBJ + 0x94: bytes([state]),
                      OBJ + 0xA8: struct.pack("<II", NAME, LINE),
                      LINE: (line if isinstance(line, bytes) else line.encode("cp932")) + b"\0",
                      NAME: "だれか".encode("cp932") + b"\0"})

    def read(address, size):
        for start, data in parts.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="TDVJ") as r:
        r.load(bundle(ROOT / "games/nds/TDVJ.lua"), "TDVJ.lua")
        r.picture(256, 384)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def test_a_talk_page_is_laid_out_on_the_grid():
    texts, lays = run([memory("そら<br>　うみ", 4)] + [memory("そら<br>　うみ")] * 10)
    assert [(t["text"], t["window"]) for t in texts] == [("そら\n　うみ", "talk")]
    (lay,) = lays
    assert lay["glyphs"] == [[18, 336, 13, 14], [31, 336, 13, 14], None, None, [31, 350, 13, 14], [44, 350, 13, 14]]
    assert lay["box"] == [18, 336, 39, 28]


def test_the_games_own_mark_gives_both_its_characters_one_cell():
    raw = "あ".encode("cp932") + b"\x82\x40" + "い".encode("cp932")   # the game's own "！？" in one cell
    texts, lays = run([memory(raw, 4)] + [memory(raw)] * 10)
    assert texts[0]["text"] == "あ！？い"
    assert lays[0]["glyphs"] == [[18, 336, 13, 14], [31, 336, 13, 14], [31, 336, 13, 14], [44, 336, 13, 14]]


def test_no_layout_on_a_question_screen_or_with_a_name_put_in():
    _, lays = run([memory("そら", 4, kind=26)] + [memory("そら", kind=26)] * 10)
    assert lays == []
    _, lays = run([memory("<cn=0001>そら", 4)] + [memory("<cn=0001>そら")] * 10)
    assert lays == []


def test_a_new_line_closes_the_layout():
    texts, lays = run([memory("そら", 4)] + [memory("そら")] * 10 + [memory("うみ", 4)] + [memory("うみ")] * 10)
    assert [t["text"] for t in texts] == ["そら", "うみ"]
    assert [lay.get("glyphs") for lay in lays] == [[[18, 336, 13, 14], [31, 336, 13, 14]], None,
                                                   [[18, 336, 13, 14], [31, 336, 13, 14]]]
