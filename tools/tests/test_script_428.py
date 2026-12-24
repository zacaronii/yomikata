"""428's script (games/psp/ULJS00219.lua): a gap inside a line (0x02 0x1E and a byte, then the character 0x8157
drawn as a space), a TIP's word, a timed wait and "…" keep the line whole; a line still being typed isn't said. The lines
are written for the test."""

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


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(more=b""):
    sj = lambda t: t.encode("shift_jis")
    script = (b"\0" * 0x20 + b"K01A_0010_0010\0" + b"\x23\x01\x03\x01" + sj("「えっ？") + b"\x02\x1e\x00"
              + b"\x01\x81\x57" + sj("そらだ」") + b"\x02\x1b\x00" + b"\x01" + sj("うみ") + b"\x02\x1b\x00" + more
              + b"\x1e\x00")  # PC stands past a press's wait
    base, holder = 0x08B73000, 0x08912340
    heap = bytearray(0x200000)
    obj = struct.pack("<4I", 0, 0x00318280, 0, 1) + struct.pack("<II", 7, base + 0x1000 + len(script))
    heap[holder - 0x08800000:holder - 0x08800000 + len(obj)] = obj
    words = struct.pack("<I", 0x46010001) + b"\0" * (0x08904000 - 0x08844000 - 4) + struct.pack("<I", 0x0E21EB91)
    heap[0x44000:0x44000 + len(words)] = words
    return sparse({0x08800000: bytes(heap), base: b"\0" * 0x1000 + script})


def test_a_gap_inside_a_line_is_a_space():
    with rd.Reader(memory(), platform="psp", game_id="ULJS00219") as r:
        r.load(bundle(ROOT / "games/psp/ULJS00219.lua"), "ULJS00219.lua")
        said = []
        for frame in range(1, 40):
            r.read = memory()
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["「えっ？　そらだ」\nうみ"]


def test_a_tips_word_a_wait_and_dots_keep_the_line_whole():
    sj = lambda t: t.encode("shift_jis")
    line = (b"\x01" + sj("「く") + b"\x02\x43\x02\x01\x00\x43\x02\x01\x00\x0f\x01\x08\x2d\x04\x00\x00\x00\x1e\x01"
            + sj("も、") + b"\x02\x6c\x12\x00\xff\xff!TIP_CXY_0001\x00\x01" + sj("ほし") + b"\x02\x6e\x00\x01"
            + sj("だ」") + b"\x02\x1b\x00")
    with rd.Reader(memory(line), platform="psp", game_id="ULJS00219") as r:
        r.load(bundle(ROOT / "games/psp/ULJS00219.lua"), "ULJS00219.lua")
        said = []
        for frame in range(1, 40):
            r.read = memory(line)
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["「えっ？\u3000そらだ」\nうみ\n「く……も、ほしだ」"]
    # the same line still being typed (the script's place inside its chain, not at a press's wait): nothing said
    with rd.Reader(memory(line[:12]), platform="psp", game_id="ULJS00219") as r:
        r.load(bundle(ROOT / "games/psp/ULJS00219.lua"), "ULJS00219.lua")
        said = []
        for frame in range(1, 40):
            r.read = memory(line[:12])
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == []
