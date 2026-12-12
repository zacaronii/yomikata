"""Dragon Quest IX's script (games/nds/YDQJ.lua) on made-up memory. The lines are written for the test."""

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


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page: str, build=b"DRAGONQUEST9YDQJ"):
    raw = page.encode("shift_jis") + b"\0" + b"\x11" * 40
    return sparse({0x023FFE00: build, PAGE: raw})


def test_a_page_is_said_once_it_has_stood_with_its_marks_taken_out():
    first = "「[空/そら]は　あおい。\\n　うみも　ひろい。<ADD>"
    second = "<CEN>くもが　ながれる。"
    moments = [memory("")] * 3 + [memory(first)] * 20 + [memory(first)] * 120 + [memory(second)] * 100
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [(frame, e["text"]) for e in r.take("text")]
    assert [t for _, t in said] == ["「空は　あおい。\n　うみも　ひろい。", "くもが　ながれる。"]
    assert said[0][0] > 3 + 30                          # not while the page could still be typing


def test_another_build_is_refused():
    with rd.Reader(memory("", build=b"DRAGONQUEST9XXXX"), platform="nds", game_id="YDQJ") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/nds/YDQJ.lua"))


def test_a_line_without_a_talk_mark_is_said_soon():
    """A battle's lines go on by themselves: one without a 「 is said after a short wait, before the next comes."""
    moments = [memory("")] * 3 + [memory("ねこが　あらわれた！")] * 40 + [memory("ねこは　にげだした！")] * 40
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [(frame, e["text"]) for e in r.take("text")]
    assert [t for _, t in said] == ["ねこが　あらわれた！", "ねこは　にげだした！"]
    assert said[0][0] < 3 + 30
