"""Megami Ibunroku Devil Survivor's layout (games/nds/CVIJ.lua), the fixed fallback: the talk window's page on a
grid, 11 dots a character and 13 a row from (22, 339). Invented text."""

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


def memory(line="", state=9, answers=0, speaker=True):
    parts = {0x023FFE00: b"D_SURVIVOR\0\0CVIJ", 0x02198040: struct.pack("<I", OBJ if line else 0)}
    if line:
        parts.update({OBJ + 0x94: bytes([state]), OBJ + 0xA0: bytes([answers]),
                      OBJ + 0xA8: struct.pack("<II", NAME if speaker else 0, LINE),
                      LINE: (line if isinstance(line, bytes) else line.encode("cp932")) + b"\0",
                      NAME: "だれか".encode("cp932") + b"\0"})

    def read(address, size):
        for start, data in parts.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments, picture=(256, 384)):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="CVIJ") as r:
        r.load(bundle(ROOT / "games/nds/CVIJ.lua"), "CVIJ.lua")
        r.picture(*picture)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def page(line, **kw):
    return [memory(line, 4, **kw)] + [memory(line, **kw)] * 10


def test_a_talk_page_is_laid_out_on_the_grid():
    texts, lays = run(page("そら<br>　うみ"))
    assert [(t["text"], t["window"]) for t in texts] == [("そら\n　うみ", "talk")]
    (lay,) = lays
    assert lay["glyphs"] == [[22, 339, 11, 13], [33, 339, 11, 13], None, None, [33, 352, 11, 13], [44, 352, 11, 13]]
    assert lay["box"] == [22, 339, 33, 26]


def test_the_games_own_mark_gives_both_its_characters_one_cell():
    raw = "あ".encode("cp932") + b"\x82\x40" + "い".encode("cp932")   # the game's own "！？" in one cell
    texts, lays = run([memory(raw, 4)] + [memory(raw)] * 10)
    assert texts[0]["text"] == "あ！？い"
    assert lays[0]["glyphs"] == [[22, 339, 11, 13], [33, 339, 11, 13], [33, 339, 11, 13], [44, 339, 11, 13]]


def test_no_layout_with_a_name_put_in_or_a_count_of_answers():
    assert run(page("<cn=0001>そら"))[1] == []
    assert run(page("そら", answers=2))[1] == []


def test_a_page_with_no_speaker_is_set_in_the_middle_of_the_three_rows():
    one = run(page("そら", speaker=False))[1]
    two = run(page("そら<br>うみ", speaker=False))[1]
    three = run(page("そ<br>う<br>や", speaker=False))[1]
    assert one[0]["glyphs"] == [[22, 352, 11, 13], [33, 352, 11, 13]]
    assert two[0]["glyphs"] == [[22, 345, 11, 13], [33, 345, 11, 13], None, [22, 358, 11, 13], [33, 358, 11, 13]]
    assert three[0]["box"] == [22, 339, 11, 39]


def test_no_layout_on_another_picture():
    assert run(page("そら"), picture=(256, 192))[1] == []


def test_a_new_line_closes_the_layout():
    texts, lays = run(page("そら") + page("うみ"))
    assert [t["text"] for t in texts] == ["そら", "うみ"]
    assert [lay.get("glyphs") for lay in lays] == [[[22, 339, 11, 13], [33, 339, 11, 13]], None,
                                                   [[22, 339, 11, 13], [33, 339, 11, 13]]]


def test_the_window_closing_closes_the_layout():
    _, lays = run(page("そら") + [memory("")])
    assert [lay.get("glyphs") is None for lay in lays] == [False, True]
