"""Strange Journey's script (games/nds/BMTJ.lua) on made-up memory. The table and the lines are written for the test."""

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
THERE, OBJECT, MESSAGE = 0x02151AAC, 0x02200000, 0x02210000
TABLE = "0100=そ\n0200=ら\n0300=う\n0400=み\n".encode()
# A speaker, a colour, そら / うみ on two rows, the page's end; then うみ and the end of the next page.
WORDS = [0x801E, 7, 0x8003, 2, 1, 2, 0x8001, 3, 4, 0x8002, 3, 4, 0x8002, 0]


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(starts, ends, typed, build=b"BMTJ"):
    window = bytearray(0x140)
    struct.pack_into("<5I", window, 0x114, MESSAGE, ends, len(WORDS), starts, typed)
    return sparse({0x023FFE00: b"MGTNDS" + bytes(6) + build, THERE: struct.pack("<I", OBJECT),
                   OBJECT: bytes(window), MESSAGE: struct.pack(f"<{len(WORDS)}H", *WORDS)})


def run(moments):
    with rd.Reader(moments[0], platform="nds", game_id="BMTJ", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/nds/BMTJ.lua"), "BMTJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def test_a_page_is_said_once_it_is_typed_whole():
    typing = [memory(0, n, n) for n in range(4, 10)]                 # the first page types: never said
    moments = [memory(0, 1, 1)] + typing + [memory(0, 10, 10)] * 5 + [memory(10, 11, 11)] * 3 + [memory(10, 13, 13)] * 5
    assert run(moments) == ["そら\nうみ", "うみ"]


def test_another_build_is_refused():
    with rd.Reader(memory(0, 10, 10, build=b"BMTX"), platform="nds", game_id="BMTJ", data={"tbl": TABLE}) as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/nds/BMTJ.lua"))


def test_the_page_up_when_the_script_starts_is_not_said():
    """After a load the game doesn't draw the page that was up again: the page up when the script starts (or a state
    loads) is taken as said, and the next one is said."""
    with rd.Reader(memory(0, 10, 10), platform="nds", game_id="BMTJ", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/nds/BMTJ.lua"), "BMTJ.lua")
        said = []                                     # no load at all: the script starts on a page that is up
        for frame, read in enumerate([memory(0, 10, 10)] * 5 + [memory(10, 13, 13)] * 5, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["うみ"]
