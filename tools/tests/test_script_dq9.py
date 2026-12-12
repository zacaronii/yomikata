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
    return sparse({0x023FFE00: build, PAGE: raw, 0x02114FCC: b"\x09\0\0\0"})  # the window is up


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


def test_a_line_without_a_talk_mark_is_not_said():
    """A battle's lines and the game's own messages go on by themselves, some faster than can be waited for: they
    aren't said; a talk's page after them is."""
    moments = [memory("")] * 3 + [memory("ねこが　あらわれた！")] * 60 + [memory("「にゃあ。")] * 60
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["「にゃあ。"]


def test_a_talks_first_page_is_said_when_no_later_page_is_up():
    """The buffer keeps a talk's pages together, parted by <PAGE>; with the window's place at no later page (here
    none at all), the first is said. Later pages: test_script_dq9_pages.py."""
    moments = [memory("")] * 3 + [memory("「いち。<PAGE>「に。")] * 120
    with rd.Reader(moments[0], platform="nds", game_id="YDQJ") as r:
        r.load(bundle(ROOT / "games/nds/YDQJ.lua"), "YDQJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["「いち。"]
