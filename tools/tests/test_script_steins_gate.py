"""Steins;Gate's script (games/psp/ULJM05887.lua): a line kept in pieces is said piece by piece with nothing left
from older pages, and the parts of a long dash are read as a dash. The lines are written for the test."""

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
HEAD = b"\x74\x06" + b"\xff" * 14


def sj(text):
    return text.encode("cp932")


def memory(page, count):
    chunks = {0x08804100: struct.pack("<I", 0x8FB10004), 0x08900000: struct.pack("<I", 0xAFB20108),
              0x08C9747A: struct.pack("<H", count) + page + bytes(600)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def said(moments):
    with rd.Reader(memory(b"", 0), platform="psp", game_id="ULJM05887") as r:
        r.load(bundle(ROOT / "games/psp/ULJM05887.lua"), "ULJM05887.lua")
        out = []
        for frame, (page, count) in enumerate(moments, 1):
            r.read = memory(page, count)
            r.frame(frame)
            out += [(e.get("speaker") or "", e["text"]) for e in r.take("text")]
        return out


def test_a_line_kept_in_pieces_is_said_without_what_older_pages_left():
    """The first piece ends in a zero, not the mark; half a character and an older page's end, mark and all, follow."""
    first = HEAD + sj("【たろ】「そらだ？　") + b"\0\xcd" + sj("まえのことば。") + b"%K%P\0"
    rest = HEAD + sj("あ、うみだ」") + b"%K%P\0" + sj("とば。") + b"%K%P\0"
    after = HEAD + sj("しずかになった。") + b"%K%P\0"
    assert said([(first, 1), (first, 1), (rest, 2), (after, 3)]) == [
        ("たろ", "「そらだ？　"), ("たろ", "あ、うみだ」"), ("", "しずかになった。")]


def test_the_first_piece_is_said_when_no_mark_is_left_after_it():
    assert said([(HEAD + sj("「そら") + b"\0", 1)]) == [("", "「そら")]


def test_the_parts_of_a_long_dash_are_a_dash():
    page = HEAD + sj("そら├┤うみ├──┤") + b"%K%P\0"
    assert said([(page, 1)]) == [("", "そら――うみ――――")]
