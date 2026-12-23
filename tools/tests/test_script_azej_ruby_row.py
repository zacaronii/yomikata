"""Zelda no Densetsu: Mugen no Sunadokei's script (games/nds/AZEJ.lua) on made-up memory: a reading on the first
character of a page's second row stands over that character, not over the row break. The lines are written for
the test."""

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
FILE, STORY, TALK = 0x021C0000, 0x021D5B24, 0x021D524C


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def text(s: str) -> bytes:
    return s.encode("utf-16-le")


def reading(over: int, kana: str) -> bytes:
    """A reading's tag: 0x001A, its length, group 0xFF, kind 2, how many characters it stands over, the kana."""
    body = bytes([0xFF, 2, 0, over]) + text(kana) + b"\0"
    return struct.pack("<H", 0x1A) + bytes([len(body) + 3]) + body


def bmg(message: bytes) -> bytes:
    """A message file holding the one message: its header, its table (INF1) and its text (DAT1)."""
    inf = b"INF1" + struct.pack("<IHH", 24, 1, 8) + b"\0" * 4 + struct.pack("<II", 2, 0)
    dat = b"DAT1" + struct.pack("<I", 8 + 2 + len(message) + 2) + b"\0\0" + message + b"\0\0"
    head = b"MESGbmg1" + struct.pack("<I", 0x20 + len(inf) + len(dat)) + b"\0" * 20
    return head + inf + dat


def test_a_reading_at_a_rows_start_stands_over_its_character():
    message = text("みずうみ\n") + reading(1, "そら") + text("空がひろい") + b"\0\0"
    data = bmg(message)
    at = FILE + data.index(text("空"))                  # the typing has come to the reading
    # the script looks back from the word for the file's header: memory before it reads as zeros
    read = sparse({0x023FFE00: b"ZELDA_DS:PH\0AZEJ", FILE - 0x20000: b"\0" * 0x20000 + data,
                   STORY: struct.pack("<I", at), TALK: b"\0\0\0\0"})
    with rd.Reader(read, platform="nds", game_id="AZEJ") as r:
        r.load(bundle(ROOT / "games/nds/AZEJ.lua"), "AZEJ.lua")
        r.frame(1)
        said = r.take("text")
    assert [e["text"] for e in said] == ["みずうみ\n空がひろい"]
    shown = said[0]["text"]
    assert [[shown[a:a + n], kana] for a, n, kana in said[0]["ruby"]] == [["空", "そら"]]
