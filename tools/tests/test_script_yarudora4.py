"""Yarudora Vol. 4's script (games/ps1/SCPS-10069.lua) on made-up memory. The lines are written for the test."""

import struct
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


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def yarudora4_memory(up: bool, strings: list[bytes] = (), at: int = -1, typed_into: int = 1,
                     words=(0x0C004B96, 0x0C00D396), answers: list[bytes] = ()):
    """What Yarudora Vol. 4's script looks at: the build's two words, its stack (with the way back from the
    menu routine while a menu is up), and a scene's strings laid one after another from 0x80188A00 with TOKEN on string `at` (none if -1) and TYPING `typed_into` bytes into it."""
    base, blob, starts = 0x80188A00, b"", []
    for s in strings:
        starts.append(base + len(blob))
        blob += s + b"\0"
    token = starts[at] if at >= 0 else 0
    stack = bytearray(0x480)
    struct.pack_into("<I", stack, 0x300, token + typed_into if at >= 0 else 0)
    if up:
        struct.pack_into("<I4xI", stack, 0x274, 0x80020008, 0x801692C4)
    menu, records = bytearray(0x55), bytearray(0x29 * 5)
    struct.pack_into("<HHI", menu, 4, 1, 4, 0x24)
    for i, answer in enumerate(answers):
        records[0x29 * i:0x29 * i + 3 + len(answer)] = b"\x01\x00\x00" + answer
    return sparse({0x801692C4: bytes(menu + records), 0x80013808: struct.pack("<I", words[0]), 0x800395C4: struct.pack("<I", words[1]),
                   0x8013224C: struct.pack("<I", token), 0x80020000: struct.pack("<I", 0x0C000000 | 0x00027BCC >> 2),
                   0x801FFB00: bytes(stack), base: blob + bytes(32)})


def test_yarudora4_says_a_line_typed_from_several_strings_as_one():
    """A line typed from three strings one after another is said once, joined, when its closing bracket is typed;
    a line whose strings stop without a closing bracket is said once nothing new has begun for 20 frames; a choice
    says what is pending first, then itself once with its answers a row each; a choice whose records still hold the
    last answers waits for its own; one with none says "[choice]" after 30 frames; another build refuses."""
    enc = lambda t: t.encode("cp932")
    strings = [enc("『あ"), enc("い"), enc("う』"), enc("『か"), b"#!"]
    line, film, choice = False, False, True
    first, second = [enc("\u3000 ｱｲ"), enc("ｳｴ")], [enc("「ｶｷ」"), enc("「ｸｹ」"), enc("「ｺ」")]
    moments = ([(film, -1, ())] + [(line, 0, ())] * 5 + [(line, 1, ())] * 5 + [(line, 2, ())] * 3
               + [(line, 4, ())] * 3 + [(line, 3, ())] * 3 + [(line, 4, ())] * 25 + [(choice, -1, first)] * 3
               + [(film, -1, first)] * 5
               + [(choice, -1, first)] * 4 + [(choice, -1, second)] * 3 + [(film, -1, second)] * 5
               + [(choice, -1, ())] * 35 + [(film, -1, ())])
    with rd.Reader(yarudora4_memory(film, strings), platform="ps1", game_id="SCPS-10069") as r:
        r.load(bundle(ROOT / "games/ps1/SCPS-10069.lua"), "SCPS-10069.lua")
        said = []
        for frame, (mode, at, answers) in enumerate(moments, 1):
            r.read = yarudora4_memory(mode, strings, at, answers=answers)
            r.frame(frame)
            said += [(frame, e.get("channel"), e["text"]) for e in r.take("text")]
    assert said == [(12, "dialogue", "『あいう』"), (38, "dialogue", "『か"),
                    (46, "choice", "あい\nうえ"), (58, "choice", "「かき」\n「くけ」\n「こ」"),
                    (95, "choice", "[choice]")]
    with rd.Reader(yarudora4_memory(False, words=(0, 0)), platform="ps1", game_id="SCPS-10069") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/ps1/SCPS-10069.lua"))
