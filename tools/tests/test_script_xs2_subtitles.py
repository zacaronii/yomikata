"""Xenosaga Episode II's script (games/ps2/SLPS-25368.lua) on made-up memory: the subtitle record the cue word
names is said once it has stood; a clear and a setting of marks are not; a place with no record is not; another
build is refused. The lines are written for the test."""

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
CUE, TRACK = 0x0011F9E0, 0x013E0000
BUILD = {0x00220000: (0x0C0858CC).to_bytes(4, "little"), 0x00140000: (0x72725389).to_bytes(4, "little")}


def record(time: int, line: bytes, kind: int = 0x40) -> bytes:
    return time.to_bytes(2, "little") + bytes([0x01, kind]) + line + b"\0"


DASH = b"\xa1\xdd"                        # a dash, in EUC-JP
LINES = [record(0x100, "そらがあおい".encode("euc_jp")), record(0x140, b"", 0xFF),
         record(0x180, b"$ay300;$xx0,10;", 0xFF),
         record(0x1C0, "あめ\\nふる ＡＢ".encode("euc_jp") + DASH + "１２".encode("euc_jp"))]


def places():
    out, at = [], TRACK
    for rec in LINES:
        out.append(at + 2)                 # the record's 0x01
        at += len(rec)
    return out


def memory(cue: int, build=BUILD, track: bytes = b"".join(LINES)):
    chunks = {**build, TRACK: track, CUE: cue.to_bytes(4, "little")}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b"\0" * size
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


def test_each_line_in_turn_and_no_clear_or_setting():
    moments = [memory(p) for p in places() for _ in range(5)]
    assert said(moments) == ["そらがあおい", "あめ\nふる ＡＢ－１２"]


def test_a_line_is_said_once_it_has_stood():
    first = places()[0]
    assert said([memory(first)] * 2) == []
    assert said([memory(first)] * 3) == ["そらがあおい"]


def test_no_record_where_the_cue_points():
    assert said([memory(TRACK + 0x10000)] * 5) == []
    assert said([memory(0)] * 5) == []


def test_another_build():
    with pytest.raises(Exception):
        said([memory(places()[0], build={0x00220000: b"\0\0\0\0"})])
