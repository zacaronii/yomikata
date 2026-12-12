"""Tales of Symphonia's script (games/gc/GTOJAF.lua) on made-up memory. The lines are written for the test."""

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
SPEAKER, PAGE = 0x806A1460, 0x806A1478


def sparse(chunks):
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def memory(page: bytes, speaker: str = "", build=b"GTOJAF"):
    sj = lambda t: t.encode("shift_jis")
    block = bytearray(0x300)
    name = sj(speaker)
    block[0:len(name)] = name
    block[0x18:0x18 + len(page)] = page
    return sparse({0x80000000: build + b"\0\0", SPEAKER: bytes(block)})


def test_a_page_with_its_speaker_said_once_it_stands():
    sj = lambda t: t.encode("shift_jis")
    first = sj("・・・") + b"\t\0\0\0\0" + sj("くもだ") + b"\n" + sj("そら") + b"\0" + sj("のこり")
    second = b"\x02\x00" + sj("うみ！") + b"\0" + sj("だ") + b"\n" + sj("そら")
    moments = [memory(b"\0")] * 5 + [memory(first, "たろ")] * 30 + [memory(second)] * 30 + [memory(second)] * 10
    with rd.Reader(moments[0], platform="gc", game_id="GTOJAF") as r:
        r.load(bundle(ROOT / "games/gc/GTOJAF.lua"), "GTOJAF.lua")
        said = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            said += [(e.get("speaker") or "", e["text"]) for e in r.take("text")]
    assert said == [("たろ", "・・・くもだ\nそら"), ("", "うみ！")]
    with rd.Reader(memory(b"\0", build=b"GTOJXX"), platform="gc", game_id="GTOJAF") as r:
        with pytest.raises(rd.ScriptError, match="another build"):
            r.load(bundle(ROOT / "games/gc/GTOJAF.lua"))
