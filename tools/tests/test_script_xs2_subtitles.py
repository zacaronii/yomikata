"""Xenosaga Episode II's script (games/ps2/SLPS-25368.lua) on made-up memory: the subtitle set out after its setting
is said once it has stood, a line of two rows with its rows broken; a setting record and a clear are not said; a
line left standing isn't said again; a place with no setting says nothing; another build is refused. The lines
are written for the test."""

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
LINE = 0x008D4800
BUILD = {0x00220000: (0x0C0858CC).to_bytes(4, "little"), 0x00140000: (0x72725389).to_bytes(4, "little")}
SETTING = b"\xff\xff$bg3;$prop1;$xx0,36;\0"
DASH = b"\xa1\xdd"                        # a dash, in EUC-JP


def record(line: bytes, across: int = 0x40, time: int = 0) -> bytes:
    return time.to_bytes(2, "little") + bytes([0x01, across]) + line + b"\0"


def eu(s: str) -> bytes:
    return s.encode("euc_jp")


ONE = SETTING + record(eu("そらがあおい"))
TWO = SETTING + record(eu("あめが") + b"\n\x01\x50" + eu("ふる ＡＢ") + DASH + eu("１２"))
MOVIE = SETTING + record(b"$ay390;$xx0,22;", 0xFF, 0x87) + record(eu("かぜがふく"), 0x7A)
CLEAR = SETTING + record(b"", 0xFF) + eu("のこり") + b"\0"


def memory(line: bytes, build=BUILD):
    chunks = {**build, LINE + 0x70: line + b"\0" * 8}

    def read(address, size):
        out = bytearray(size)
        for start, data in chunks.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def said(moments):
    with rd.Reader(moments[0], platform="ps2", game_id="SLPS-25368") as r:
        r.load(bundle(ROOT / "games/ps2/SLPS-25368.lua"), "SLPS-25368.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
    return out


def test_each_line_in_turn():
    moments = [memory(x) for x in (ONE, TWO, MOVIE) for _ in range(5)]
    assert said(moments) == ["そらがあおい", "あめが\nふる ＡＢ－１２", "かぜがふく"]


def test_a_clear_is_not_said_and_a_line_left_standing_once():
    moments = [memory(x) for x in (ONE, CLEAR, ONE) for _ in range(5)] + [memory(ONE)] * 20
    assert said(moments) == ["そらがあおい", "そらがあおい"]


def test_a_line_is_said_once_it_has_stood():
    assert said([memory(ONE)] * 2) == []
    assert said([memory(ONE)] * 3) == ["そらがあおい"]


def test_no_setting():
    assert said([memory(b"\0" * 64)] * 5) == []
    assert said([memory(record(eu("そらがあおい")))] * 5) == []


def test_another_build():
    with pytest.raises(Exception):
        said([memory(ONE, build={0x00220000: b"\0\0\0\0"})])
