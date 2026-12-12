"""Eternal Arcadia Legends' script (games/gc/GEAJ8P.lua) on made-up memory. The lines are written for the test."""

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
TABLE, RECORDS, TASK, MESSAGE = 0x80305588, 0x80EFE120, 0x80F137C0, 0x80F202CC


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(message, build=b"GEAJ8P", mark=0x004D5F00):
    task = bytearray(0x100)
    struct.pack_into(">I", task, 0x7C, mark)
    struct.pack_into(">I", task, 0x88, MESSAGE if message else 0)
    records = struct.pack(">4I", 6, 0, 0, 0x80F100C0) + struct.pack(">4I", 5, 0, 0, TASK + 0x80)
    return sparse({0x80000000: build + b"\0\0", TABLE: struct.pack(">4I", RECORDS, RECORDS + 0x1000, 0x01000002, 2),
                   RECORDS: records, TASK: bytes(task),
                   MESSAGE: (message or b"") + b"\0" * 16})


def run(moments):
    with rd.Reader(moments[0], platform="gc", game_id="GEAJ8P") as r:
        r.load(bundle(ROOT / "games/gc/GEAJ8P.lua"), "GEAJ8P.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def sj(s):
    return s.encode("shift_jis")


def test_a_talk_is_said_with_who_speaks_once_it_has_stood():
    page = b"\\h(" + sj("《そら》") + b")" + sj("やあ") + b"\\n" + sj("うみへ　いこう") + b"\\e"
    plain = b"\\h(" + sj("　") + b")" + sj("ふねが　くる") + b"\\c"
    assert run([memory(None)] * 3 + [memory(page)] * 200 + [memory(plain)] * 200) == \
        ["《そら》\nやあ\nうみへ　いこう", "ふねが　くる"]


def test_a_page_not_yet_typed_out_is_not_said():
    page = b"\\h(" + sj("　") + b")" + sj("まだ　とちゅう") + b"\\e"
    assert run([memory(page)] * 40) == []


def test_a_task_that_isnt_a_script_is_passed_over():
    page = b"\\h(" + sj("　") + b")" + sj("ちがう") + b"\\e"
    assert run([memory(page, mark=0)] * 200) == []


def test_another_build_is_refused():
    with rd.Reader(memory(None, build=b"GEAE8P"), platform="gc", game_id="GEAJ8P") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/gc/GEAJ8P.lua"))
