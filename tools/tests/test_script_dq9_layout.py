"""Dragon Quest IX's layout (games/nds/YDQJ.lua), the fixed fallback: a talk's page on a grid, 12 dots a character
and 20 a row from (3, 314), the 「 in the first cell. Invented text."""

import os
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
PAGE = 0x02118F44


def memory(page: str, up=True):
    raw = page.encode("shift_jis") + b"\0" + b"\x11" * 40
    chunks = {0x023FFE00: b"DRAGONQUEST9YDQJ", PAGE: raw, 0x02114FCC: b"\x09\0\0\0" if up else bytes(4)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments):
    events = []
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        r.picture(256, 384)
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def test_a_talk_page_is_laid_out_from_its_bracket_with_the_name_left_out():
    page = "たろう「[空/そら]は\\n　うみ<ADD>"
    texts, lays = run([memory("")] * 3 + [memory(page)] * 80)
    assert [(t["text"], t["window"]) for t in texts] == [("たろう「空は\n　うみ", "message")]
    (lay,) = lays
    assert lay["glyphs"] == [None, None, None, [3, 314, 12, 20], [15, 314, 12, 20], [27, 314, 12, 20],
                             None, None, [15, 334, 12, 20], [27, 334, 12, 20]]
    assert lay["box"] == [3, 314, 36, 40]
    assert lay["space"] == [256, 384]


def test_the_narration_gets_no_layout():
    texts, lays = run([memory("")] * 3 + [memory("<CEN>くもが　ながれる。")] * 80)
    assert len(texts) == 1
    assert lays == []


def test_the_window_going_closes_the_layout():
    page = "「そら<ADD>"
    texts, lays = run([memory("")] * 3 + [memory(page)] * 80 + [memory(page, up=False)])
    assert [lay.get("glyphs") for lay in lays] == [[[3, 314, 12, 20], [15, 314, 12, 20], [27, 314, 12, 20]], None]
