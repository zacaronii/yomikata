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
MARK = b"\xCD\xCC\x4C\x3F\x44\x55\0\0\x04\x04\0\0"


def memory(page: str, build=b"affinityTesterScn", window=WINDOW):
    placed = {0x1B46C400: build,
              window: MARK + struct.pack("<II", 0x084A8188, 0x084A86DC) + page.encode("utf-16-le") + b"\0\0"}

    def read(address, size):
        out = bytearray(size)
        for start, data in placed.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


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
    with rd.Reader(memory("", build=b"somethingElseScnX"), platform="3ds", game_id="CTR-P-EC6J") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/3ds/CTR-P-EC6J.lua"))
