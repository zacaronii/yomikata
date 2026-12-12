"""Tomodachi Collection Shin Seikatsu's script (games/3ds/CTR-P-EC6J.lua) on made-up memory. The lines are written
for the test."""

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
WINDOW = 0x1A0A82C4
MARK = b"\xCD\xCC\x4C\x3F\x44\x55\0\0"
BUILD = {0x1B46C400: b"affinityTesterScn"}


def box(at, page, size=0x404, opacity=255, flags=3):
    """A box of text: its opacity and flags before the header, its text after."""
    return {at - 0x77: bytes([opacity, 0, flags]),
            at: MARK + struct.pack("<III", size, 0x084A8188, 0x084A86DC) + page.encode("utf-16-le") + b"\0\0"}


def placed(*parts):
    pieces = {k: v for part in (BUILD, *parts) for k, v in part.items()}

    def read(address, size):
        out = bytearray(size)
        for start, data in pieces.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def memory(page: str, window=WINDOW, **how):
    return placed(box(window, page, **how))


def run(moments):
    with rd.Reader(moments[0], platform="3ds", game_id="CTR-P-EC6J") as r:
        r.load(bundle(ROOT / "games/3ds/CTR-P-EC6J.lua"), "CTR-P-EC6J.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def test_a_page_is_said_once_it_has_stood():
    moments = [memory("")] * 3 + [memory("そらが　あおい。")] * 60 + [memory("うみが　ひろい。")] * 200
    assert run(moments) == ["うみが　ひろい。"]


def test_each_page_that_stands_is_said_once():
    moments = [memory("そらが　あおい。")] * 200 + [memory("うみが　ひろい。")] * 200 + [memory("うみが　ひろい。")] * 50
    assert run(moments) == ["そらが　あおい。", "うみが　ひろい。"]


def test_a_window_elsewhere_is_found():
    moments = [memory("やまが　たかい。", window=0x1A166AC4)] * 200
    assert run(moments) == ["やまが　たかい。"]


def test_another_build_is_refused():
    with rd.Reader(placed({0x1B46C400: b"somethingElseScnX"}), platform="3ds", game_id="CTR-P-EC6J") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/3ds/CTR-P-EC6J.lua"))


def test_a_page_left_in_a_closed_window_is_not_said():
    """The window closes before the page has stood, and keeps its text."""
    moments = [memory("そらが　あおい。")] * 60 + [memory("そらが　あおい。", opacity=0)] * 200
    assert run(moments) == []


def test_what_a_mii_says_is_said_once_its_box_is_shown():
    """The box has the line before it is shown; a talk window closed beside it keeps its page."""
    mii = 0x1A07DDC8
    old = box(WINDOW, "うみが　ひろい。", opacity=0)
    hidden = placed(old, box(mii, "かぜが　つよい。", size=0x204, flags=0))
    shown = placed(old, box(mii, "かぜが　つよい。", size=0x204, flags=1))
    assert run([hidden] * 200) == []
    assert run([hidden] * 200 + [shown] * 200) == ["かぜが　つよい。"]


def test_a_button_is_not_said():
    assert run([memory("けってい", size=0x44)] * 200) == []


def test_a_page_is_not_said_again_when_the_boxes_are_looked_for_again():
    """Another box goes away: the boxes are looked for again, and the page still up isn't said twice."""
    page, other = box(WINDOW, "そらが　あおい。"), box(0x1A65F250, "", size=0x204)
    assert run([placed(page, other)] * 200 + [placed(page)] * 300) == ["そらが　あおい。"]
