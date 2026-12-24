"""Xenosaga Episode I's script (games/ps2/SLPS-29002.lua) on made-up memory: a talk window's page is said with its
speaker once it waits for a press and has stood, its rows broken and colours left out; a page still being typed,
or scrolling, isn't said;
a scene's subtitle is said as soon as it has stood, once, though its last frame adds a colour's end; rows left
after a close aren't said; a page shown again after a clear is said again; a mark of the message's in a row shows
nothing; a byte not understood leaves the page unsaid; another build is refused. The lines are written for the
test."""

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
WINDOW = 0x004D7B90
ROW_AT = (0x004D7D20, 0x004D7D9E, 0x004D7E1C)
NAME_AT = 0x004D7E9A
BUILD = {0x00240000: (0x2404001B).to_bytes(4, "little"), 0x00300000: (0x0040282D).to_bytes(4, "little")}
ON, WHOLE = 0x01, 0x02
TALK, SUBTITLE = 3, 4
COLOUR = b"\x19\x01", b"\x19\x00"


def eu(s: str) -> bytes:
    return s.encode("euc_jp")


def memory(rows, state=0x55 | WHOLE, kind=TALK, name=b"", build=BUILD, turn=0, phase=0x08):
    """The object with rows (bytes each, top first) laid in its three buffers, turned round by `turn`."""
    buffers = [ROW_AT[(k + turn) % 3] for k in range(3)]
    obj = bytearray(0x400)
    obj[0x10] = state
    obj[0x14:0x16] = phase.to_bytes(2, "little")
    obj[0x16:0x18] = kind.to_bytes(2, "little")
    obj[0xA8:0xAC] = NAME_AT.to_bytes(4, "little")
    for k, at in enumerate(buffers):
        obj[0x184 + 4 * k:0x188 + 4 * k] = at.to_bytes(4, "little")
    for k, at in enumerate(buffers):
        data = rows[k] if k < len(rows) else b""
        obj[at - WINDOW:at - WINDOW + len(data) + 1] = data + b"\0"
    obj[NAME_AT - WINDOW:NAME_AT - WINDOW + len(name) + 1] = name + b"\0"
    chunks = {**build, WINDOW: bytes(obj)}

    def read(address, size):
        out = bytearray(size)
        for start, data in chunks.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def said(moments, speakers=False):
    with rd.Reader(moments[0], platform="ps2", game_id="SLPS-29002") as r:
        r.load(bundle(ROOT / "games/ps2/SLPS-29002.lua"), "SLPS-29002.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [(e["text"], e.get("speaker")) if speakers else e["text"] for e in r.take("text")]
    return out


PAGE = [eu("そらが") + COLOUR[0] + eu("あおい") + COLOUR[1] + eu("ね\n"), eu("かぜがふく")]
TYPING = [eu("そらが")]
OTHER = [eu("ＡＢの１２")]


def test_a_talk_page_with_its_speaker_rows_broken_and_colours_left_out():
    moments = [memory(PAGE, name=eu("あかいひと"))] * 5 + [memory(OTHER, name=eu("あおいひと"))] * 5
    assert said(moments, speakers=True) == [("そらがあおいね\nかぜがふく", "あかいひと"), ("ＡＢの１２", "あおいひと")]


def test_rows_are_read_in_the_order_the_pointers_give():
    assert said([memory(PAGE, turn=1)] * 5) == ["そらがあおいね\nかぜがふく"]


def test_a_talk_page_being_typed_is_not_said():
    assert said([memory(TYPING, state=0x55, phase=0)] * 10) == []
    assert said([memory(TYPING, state=0x55, phase=0)] * 5 + [memory(PAGE)] * 5) == ["そらがあおいね\nかぜがふく"]


def test_rows_while_the_window_scrolls_are_not_said_and_a_full_window_waiting_is():
    full = [eu("いち\n"), eu("に\n"), eu("さん\n")]
    moving = [eu("に\n"), eu("さん\n")]
    after = [eu("に\n"), eu("さん\n"), eu("し")]
    moments = [memory(full, phase=0x11)] * 4 + [memory(moving, phase=0x0A)] * 6 + [memory(after, phase=0x08)] * 4
    assert said(moments) == ["いち\nに\nさん", "に\nさん\nし"]


def test_a_page_is_said_once_it_has_stood_and_once_only():
    assert said([memory(PAGE)] * 2) == []
    assert said([memory(PAGE)] * 3) == ["そらがあおいね\nかぜがふく"]
    assert said([memory(PAGE)] * 30) == ["そらがあおいね\nかぜがふく"]


def test_a_row_end_blink_does_not_say_a_page_early_or_twice():
    moments = [memory(PAGE, phase=0x0A), memory(PAGE, state=0x55, phase=0)] + [memory(PAGE)] * 5
    assert said(moments) == ["そらがあおいね\nかぜがふく"]


def test_a_subtitle_is_said_once_though_its_last_frame_adds_a_colour_end():
    line = [COLOUR[0] + eu("ほしがみえる")]
    moments = [memory(line, state=0x55, kind=SUBTITLE)] * 8 + [memory([line[0] + COLOUR[1]], kind=SUBTITLE)]
    assert said(moments) == ["ほしがみえる"]


def test_the_same_subtitle_again_after_a_clear_is_said_again():
    line = [eu("はい")]
    moments = ([memory(line, state=0x55, kind=SUBTITLE)] * 4 + [memory([], state=0x55, kind=SUBTITLE)] * 2
               + [memory(line, state=0x55, kind=SUBTITLE)] * 4)
    assert said(moments) == ["はい", "はい"]


def test_rows_left_after_a_close_are_not_said():
    assert said([memory(PAGE, state=0x46)] * 10) == []


def test_a_mark_of_the_message_in_a_row_shows_nothing():
    assert said([memory([b"\n", eu("  みだし  \n"), b"\x01\x00"])] * 5) == ["みだし"]


def test_a_byte_not_understood_leaves_the_page_unsaid():
    assert said([memory([eu("そら") + b"\x05" + eu("うみ")])] * 5) == []


def test_another_kind_of_window_is_not_read():
    assert said([memory(PAGE, kind=2)] * 5) == []


def test_another_build_is_refused():
    other = {0x00240000: b"\0\0\0\0", 0x00300000: b"\0\0\0\0"}
    with pytest.raises(rd.ScriptError, match="another build"):
        said([memory(PAGE, build=other)] * 3)
