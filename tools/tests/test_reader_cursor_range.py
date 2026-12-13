"""A script that hands reader.cursor a number no choice has (a game's own, while its choice opens) goes on reading."""
import os
import struct

import pytest

from yomikata import reader as rd

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)


def test_a_cursor_out_of_range_is_on_no_answer_and_the_script_goes_on():
    memory = bytearray(0x1000)
    with rd.Reader(lambda a, n: bytes(memory[a - 0x80000000:a - 0x80000000 + n]), platform="gc", game_id="GXXJ01") as r:
        r.load("reader.on_frame(function() reader.cursor(mem.u32be(0x80000100)) end)", "t.lua")
        struct.pack_into(">I", memory, 0x100, 0xFFFFFFFF)
        for frame in range(1, 20):                       # more than the failures that end a callback
            r.frame(frame)
        struct.pack_into(">I", memory, 0x100, 2)
        r.frame(20)
        struct.pack_into(">I", memory, 0x100, 64)
        r.frame(21)
        events = r.take()                                # all of them at once: taking one kind forgets the rest
        assert [e["index"] for kind, e in events if kind == "cursor"] == [-1, 2, -1]
        warned = [e for kind, e in events if kind == "log" and "cursor" in e["message"]]
        assert len(warned) == 1 and warned[0]["level"] == "warning"
