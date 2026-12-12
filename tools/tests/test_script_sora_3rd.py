"""Sora no Kiseki the 3rd's script (games/psp/ULJM05353.lua) on made-up memory: SC's reader at this game's places,
the window's object keeping its page 0x18 bytes earlier. The lines are written for the test."""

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
WORDS = (0x08904000, 0xAFA30120, 0x08944000, 0x0E24E401)
WINDOWS, SCENA, NAMES = 0x08BD5C14, 0x08BFE138, 0x08C7334C
COPY, OBJECT, PROGRAM, PARTY = 0x09EFD4AC, 0x099D24B0, 0x08CC15F0, 0x095C16A0


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page, number=0x0B, inline=False, build=True):
    """The build's two words, the window's object (page None: no window), the copy of a made-up line its page
    points into, the map's scena with that line after its talk command and its names, and the party's names."""
    line = "#6Pくも#2Rそら#だ\x02\x03かぜ\x01つき\x02".encode("shift_jis")
    starts = [0, line.index(b"\x03") + 1, len(line)]
    window = bytearray(0x100)
    if page is not None:
        struct.pack_into("<2I", window, 0x60, COPY + starts[page + 1], COPY + starts[page])
    talk = (b"\x5c" + struct.pack("<H", number) + "ゆき".encode("shift_jis") + b"\0" if inline
            else b"\x5b" + struct.pack("<H", number))
    program = (b"\0" * 0x40 + talk + line + b"\0" + b"\x01" * 8 + b"@FileName\0" +
               "いち\0にい\0さん\0よん\0".encode("shift_jis"))
    party = bytearray(4) + b"\0" * 34 + "ほし".encode("shift_jis") + b"\0"
    struct.pack_into("<2H", party, 0, 4, 4)
    w0, v0, w1, v1 = WORDS
    return sparse({w0: struct.pack("<I", v0 if build else 0), w1: struct.pack("<I", v1),
                   WINDOWS: struct.pack("<I", OBJECT if page is not None else 0), OBJECT: bytes(window),
                   COPY - 0x40: b"\1" * 0x3F + b"\0" + line + b"\0",
                   SCENA: struct.pack("<I", PROGRAM), PROGRAM: program,
                   NAMES: struct.pack("<I", PARTY), PARTY: bytes(party)})


def test_sora_3rd_says_each_page_once_with_its_speaker_and_another_build_refuses():
    for number, inline, who in ((0x0B, False, "よん"), (0x101, False, "ほし"), (0x09, True, "ゆき")):
        with rd.Reader(memory(None), platform="psp", game_id="ULJM05353") as r:
            r.load(bundle(ROOT / "games/psp/ULJM05353.lua"), "ULJM05353.lua")
            said = []
            for frame, page in enumerate([None] * 20 + [0] * 20 + [1] * 20 + [None] * 20, 1):
                r.read = memory(page, number=number, inline=inline)
                r.frame(frame)
                said += [(e.get("speaker"), e["text"]) for e in r.take("text")]
            assert [text for _, text in said] == ["くもだ", "かぜ\nつき"]
            assert said[0][0] == who
    with rd.Reader(memory(None, build=False), platform="psp", game_id="ULJM05353") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/psp/ULJM05353.lua"))
