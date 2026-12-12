"""TWEWY's script (games/nds/AWLJ.lua) on made-up memory. The lines and the table are written for the test."""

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
BUFFER, COUNTER, TEXT = 0x022E29C0, 0x0206D1DA, 0x02080D00
TABLE = "0108=、\n0110=！\n0122=…\n0400=空\n".encode()
H = "ぁあぃいぅうぇえぉおかがきぎくぐけげこごさざしじすずせぜそぞただちぢっつづてでとどなにぬねのはばぱひびぴふぶぷへべぺほぼぽ" \
    "まみむめもゃやゅゆょよらりるれろゎわゐゑをん"


def codes(s):
    out = []
    for c in s:
        signs = {"、": 0x108, "！": 0x110, "…": 0x122, "空": 0x400, "\n": 0xFFFE}
        if c in signs:
            out.append(signs[c])
        elif c in H:
            out.append(95 + H.index(c))
        else:
            out.append(178 + H.index(chr(ord(c) - 0x60)))
    return out


def scene(bubbles):
    words = []
    for b in bubbles:
        words += codes(b) + [0xFFFF]
    return bytes(0x20) + struct.pack(f"<{len(words)}H", *words) + bytes(8)


BUBBLES = ["…", "そら、", "空が\nあおい！", "ウミ"]


def memory(step, shown=True):
    chunks = {0x023FFE00: b"\0" * 12 + b"AWLJ", BUFFER: struct.pack("<I", TEXT),
              COUNTER: struct.pack("<H", step), TEXT: scene(BUBBLES) if shown else bytes(64)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def run(moments):
    with rd.Reader(moments[0], platform="nds", game_id="AWLJ", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/nds/AWLJ.lua"), "AWLJ.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    return said


def test_the_bubble_the_counter_names_is_said_once_the_scene_text_has_come():
    moments = [memory(0, False)] * 3 + [memory(1, False)] * 10 + [memory(1)] * 5 + [memory(1, False)] * 60 \
        + [memory(2, False)] * 10 + [memory(2)] * 5 + [memory(2, False)] * 60
    assert run(moments) == ["空が\nあおい！", "ウミ"]


def test_without_the_scene_text_since_the_step_nothing_is_said():
    moments = [memory(1)] * 5 + [memory(2, False)] * 80
    assert run(moments) == []


def test_another_build_is_refused():
    def read(address, size):
        return (b"\0" * 12 + b"AWLX")[address - 0x023FFE00:][:size] if address >= 0x023FFE00 else b""
    with rd.Reader(read, platform="nds", game_id="AWLJ", data={"tbl": TABLE}) as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/nds/AWLJ.lua"))
