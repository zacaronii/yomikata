"""Oide yo Doubutsu no Mori's script (games/nds/ADMJ.lua) on made-up memory. The lines are written for the test."""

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
THERE, PAGE = 0x0230ED40, 0x02370FD4


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page, code=b"ADMJ", mark=0x0230EC9C):
    raw = page if isinstance(page, bytes) else page.encode("shift_jis")
    block = struct.pack("<I", mark) + raw + b"\0" + bytes(40)
    return sparse({0x023FFE00: b"\0" * 12 + code, THERE: struct.pack("<I", PAGE), PAGE - 4: block})


def test_a_page_is_said_once_it_has_stood():
    moments = [memory("")] * 3 + [memory("やあ、\nそらは　あおいね")] * 80 + [memory("うみも　ひろいね")] * 80
    with rd.Reader(moments[0], platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [(frame, e["text"]) for e in r.take("text")]
    assert [t for _, t in said] == ["やあ、\nそらは　あおいね", "うみも　ひろいね"]
    assert said[0][0] > 3 + 30


def test_another_build_is_refused():
    with rd.Reader(memory("", code=b"ADMX"), platform="nds", game_id="ADMJ") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/nds/ADMJ.lua"))


def test_a_colour_command_is_stepped_over_and_a_label_isnt_said():
    named = "やあ、".encode("shift_jis") + b"\x1a\x06\xff\x00\x00\x05" + "たろ".encode("shift_jis") \
        + b"\x1a\x06\xff\x00\x00\x00" + "くん".encode("shift_jis")
    moments = [memory("")] * 3 + [memory("ラベル", mark=0)] * 80 + [memory(named)] * 80
    with rd.Reader(moments[0], platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["やあ、たろくん"]


def test_the_second_window_is_read_too():
    """Indoors the town hall's talk is in the second window (0x94 bytes on), its page behind that window's address."""
    second = 0x0230ED30
    block = struct.pack("<I", second) + "ようこそ".encode("shift_jis") + b"\0" + bytes(20)
    def read_at(address, size, chunks={0x023FFE00: b"\0" * 12 + b"ADMJ", second + 0xA4: struct.pack("<I", 0x02394900),
                                       0x02394900 - 4: block}):
        return sparse(chunks)(address, size)
    with rd.Reader(read_at, platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        said = []
        for frame in range(1, 80):
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["ようこそ"]


def test_a_page_stopped_partway_is_said_only_whole():
    """The typing stops partway (the message's cursor at a stop command) with the copy standing: nothing is said until
    the page has typed on and stood whole."""
    message = 0x02371410
    def moment(page, cursor_at_stop):
        read = memory(page)
        text = b"\x1a\x07\x01\x00\x00\x14\x00" if cursor_at_stop else b"\x0a\x1a\x05\x07\x00\x00"
        extra = sparse({0x0230EBF4: struct.pack("<I", message), message + 0x8FC: struct.pack("<I", message + 0x140),
                        message + 0x140: text})
        return lambda address, size: read(address, size) or extra(address, size)
    def waiting(page):                            # just past the stop, while it lasts
        read = memory(page)
        extra = sparse({0x0230EBF4: struct.pack("<I", message), message + 0x8FC: struct.pack("<I", message + 0x147),
                        message + 0x140: b"\x1a\x07\x01\x00\x00\x14\x00\x0a\x82\xa0"})
        return lambda address, size: read(address, size) or extra(address, size)
    moments = [memory("")] * 3 + [moment("そうか", True)] * 2 + [waiting("そうか")] * 120 \
        + [moment("そうか\nうみへ　いくのか", False)] * 80
    with rd.Reader(moments[0], platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["そうか\nうみへ　いくのか"]


def test_a_message_ending_on_a_stop_is_still_said():
    message = 0x02371410
    read = memory("それじゃ")
    extra = sparse({0x0230EBF4: struct.pack("<I", message), message + 0x8FC: struct.pack("<I", message + 0x147),
                    message + 0x140: b"\x1a\x07\x01\x00\x00\x14\x00\x00\x00"})
    moments = [memory("")] * 3 + [lambda address, size: read(address, size) or extra(address, size)] * 80
    with rd.Reader(moments[0], platform="nds", game_id="ADMJ") as r:
        r.load(bundle(ROOT / "games/nds/ADMJ.lua"), "ADMJ.lua")
        said = []
        for frame, read_at in enumerate(moments, 1):
            r.read = read_at
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["それじゃ"]
