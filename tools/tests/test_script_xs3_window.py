"""Xenosaga Episode III's script (games/ps2/SLPS-25640.lua) on made-up memory: a talk window's page is said with its
speaker once it is whole and has stood, its rows broken; a page still being typed isn't said; nothing is said while
no window is up, though the objects are left; a page shown again after a close is said again; a movie's caption
is said, its rows broken, and its clear isn't; a page dimmed while another window speaks isn't said again;
another build is refused. The lines are written for the test."""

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
TEXT = 0x007E66B4
OPEN = 0x004C6576
BUILD = {0x00140000: (0x5622000A).to_bytes(4, "little"), 0x00200000: (0x0C080854).to_bytes(4, "little")}
DRAW = b"\xff\xff\xff\x0b\x19\x02\x0d\x02\x12\x0f\x0f\x0c\x30\x68\x70"   # bytes for drawing, as the game's


def eu(s: str) -> bytes:
    return s.encode("euc_jp")


def head(flag: int, across: int, down: int) -> bytes:
    return bytes([flag, 0x07]) + across.to_bytes(2, "big") + down.to_bytes(2, "big")


def full(s: str) -> bytes:
    return eu(s) + b"\x0f\x44\x01\x80"


def window(name: str, page: bytes) -> bytes:
    return (head(0, 0x2D, 0x149) + DRAW + b"$shadow+2,+3,000000;$prop1;$xx3,0;" + eu(name) + b"\0"
            + head(8, 0x24, 0x163) + DRAW + b"$rubyy-4;$prop1;$xx3,0;" + page + b"\0" + b"\0\x01\x80\0\0")


def caption(line: bytes) -> bytes:
    return (head(0, 0, 0x13D) + b"\xff\xff\xff$bg3;$prop1;$han1;\0" + b"\x01\xff$ay365;$xx0,32;\0"
            + bytes([0x01, 0x95]) + line + b"\0")


PAGE = window("あかいひと", full("そらがあおい\nかぜがふく"))
TYPING = window("あかいひと", eu("そらが") + b"\x0f\x44\x01\x60" + eu("あ") + b"\x0f\x44\x01\x80")
OTHER = window("あおいひと", full("ＡＢの１２"))
MOVIE = caption(eu("Ｘ．Ｙ．１２３４　ほしのなまえ"))
TWO_ROWS = caption(eu("あめが") + b"\n\x01\x50" + eu("ふる"))
CLEARED = caption(b"")


def memory(objects: bytes, shown: bool = True, build=BUILD):
    chunks = {**build, TEXT: objects + b"\0" * 8, OPEN: bytes([4 if shown else 8])}

    def read(address, size):
        out = bytearray(size)
        for start, data in chunks.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def said(moments, speakers=False):
    with rd.Reader(moments[0], platform="ps2", game_id="SLPS-25640") as r:
        r.load(bundle(ROOT / "games/ps2/SLPS-25640.lua"), "SLPS-25640.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [(e["text"], e.get("speaker")) if speakers else e["text"] for e in r.take("text")]
    return out


def test_each_page_in_turn_with_its_speaker():
    moments = [memory(x) for x in (PAGE, OTHER) for _ in range(5)]
    assert said(moments, speakers=True) == [("そらがあおい\nかぜがふく", "あかいひと"), ("ＡＢの１２", "あおいひと")]


def test_a_page_being_typed_is_not_said():
    assert said([memory(TYPING)] * 10) == []
    assert said([memory(TYPING)] * 5 + [memory(PAGE)] * 5) == ["そらがあおい\nかぜがふく"]


def test_a_page_is_said_once_it_has_stood_and_once_only():
    assert said([memory(PAGE)] * 2) == []
    assert said([memory(PAGE)] * 3) == ["そらがあおい\nかぜがふく"]
    assert said([memory(PAGE)] * 30) == ["そらがあおい\nかぜがふく"]


def test_nothing_while_no_window_is_up():
    assert said([memory(PAGE, shown=False)] * 10) == []


def test_a_page_shown_again_after_a_close_is_said_again():
    moments = [memory(PAGE)] * 5 + [memory(PAGE, shown=False)] * 5 + [memory(PAGE)] * 5
    assert said(moments) == ["そらがあおい\nかぜがふく"] * 2


def test_a_page_dimmed_is_not_said_again():
    dim = window("あかいひと", b"\x0c\x50\x50\x70" + full("そらがあおい\nかぜがふく"))
    moments = [memory(x) for x in (PAGE, dim, PAGE) for _ in range(5)]
    assert said(moments) == ["そらがあおい\nかぜがふく"]


def test_a_caption_is_said_and_its_clear_is_not():
    moments = [memory(x, shown=False) for x in (MOVIE, CLEARED, TWO_ROWS) for _ in range(5)]
    assert said(moments) == ["Ｘ．Ｙ．１２３４　ほしのなまえ", "あめが\nふる"]


def test_another_build_is_refused():
    other = {0x00140000: b"\0\0\0\0", 0x00200000: b"\0\0\0\0"}
    with pytest.raises(rd.ScriptError, match="another build"):
        said([memory(PAGE, build=other)] * 3)
