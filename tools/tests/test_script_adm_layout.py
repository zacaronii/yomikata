"""Oide yo Doubutsu no Mori's layout (games/nds/ADMJ.lua), the fixed fallback: the talk window's page on a grid,
10 dots a character and 16 a row from (48, 328). Invented text."""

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
WINDOWS, PAGE = (0x0230EC9C, 0x0230ED30), 0x02250000


def memory(page=b"", window=0):
    parts = {0x023FFE0C: b"ADMJ"}
    if page:
        at = WINDOWS[window]
        raw = page if isinstance(page, bytes) else page.encode("cp932")
        parts.update({at + 0xA4: struct.pack("<I", PAGE), PAGE - 4: struct.pack("<I", at) + raw + b"\0"})

    def read(address, size):
        for start, data in parts.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return bytes(size) if 0x02000000 <= address < 0x02400000 else b""
    return read


def run(moments, picture=(256, 384)):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        r.picture(*picture)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def stand(page, frames=80, window=0):
    return [memory(page, window)] * frames


def test_a_page_is_laid_out_on_the_grid():
    texts, lays = run(stand("そら\n　うみ"))
    assert [t["text"] for t in texts] == ["そら\n　うみ"]
    (lay,) = lays
    assert lay["glyphs"] == [[48, 328, 10, 16], [58, 328, 10, 16], None, None, [58, 344, 10, 16],
                             [68, 344, 10, 16]]
    assert lay["box"] == [48, 328, 30, 32]


def test_a_colour_command_draws_nothing_and_a_name_in_it_is_text():
    page = b"\x1a\x06\xff\x00\x00\x05" + "やま".encode("cp932") + b"\x1a\x06\xff\x00\x00\x00" + "だ".encode("cp932")
    texts, lays = run(stand(page))
    assert texts[0]["text"] == "やまだ"
    assert lays[0]["glyphs"] == [[48, 328, 10, 16], [58, 328, 10, 16], [68, 328, 10, 16]]


def test_the_trimmed_ends_have_no_glyphs():
    texts, lays = run(stand("\nそら\n"))
    assert texts[0]["text"] == "そら"
    assert lays[0]["glyphs"] == [[48, 344, 10, 16], [58, 344, 10, 16]]


def test_no_layout_with_a_one_byte_character_or_another_picture():
    _, lays = run(stand(b"A" + "そら".encode("cp932")))
    assert lays == []
    _, lays = run(stand("そら"), picture=(256, 192))
    assert lays == []


def test_the_layout_closes_when_the_page_changes_or_goes():
    texts, lays = run(stand("そら") + stand("うみ") + [memory()] * 3)
    assert [t["text"] for t in texts] == ["そら", "うみ"]
    assert [lay.get("glyphs") for lay in lays] == [[[48, 328, 10, 16], [58, 328, 10, 16]], None,
                                                   [[48, 328, 10, 16], [58, 328, 10, 16]], None]


def test_the_second_window_has_its_own_name():
    _, lays = run(stand("そら", window=1))
    assert [lay["window"] for lay in lays] == ["talk2"]


def with_choice(read):
    word = struct.pack("<I", 0x02311000)

    def both(address, size):
        if 0x0230EEE8 <= address < 0x0230EEEC:
            return word[address - 0x0230EEE8:][:size]
        return read(address, size)
    return both


def test_a_choice_box_over_the_page_closes_its_layout():
    texts, lays = run(stand("そら") + [with_choice(memory("そら"))] * 3)
    assert [t["text"] for t in texts] == ["そら"]
    assert [lay.get("glyphs") for lay in lays] == [[[48, 328, 10, 16], [58, 328, 10, 16]], None]


def test_a_page_said_with_a_choice_up_is_not_laid_out():
    texts, lays = run([with_choice(memory("そら"))] * 80)
    assert [t["text"] for t in texts] == ["そら"] and lays == []
