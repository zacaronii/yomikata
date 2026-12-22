"""Persona 2: Tsumi's layout (games/ps1/SLPS-02100.lua, lib/persona2.lua): Batsu's cells, from the window object's
+0x20 (the first row's x and y) with rows its +0x28 apart; nothing after a speaker's name by number or the hero's
name. Invented text."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, P2_OBJECT_AT, P2_SCENE, P2_TEXT_AT, P2_UP, P2_WINDOW, p2_codes, sparse  # noqa: E402

NEWLINE, END, SPEAKER, HERO = (bytes.fromhex(h) for h in ("0111", "0311", "0B12 0100", "1211"))


def memory(message: bytes = b"", up: int = 1, corner=(16, 170), pitch: int = 14):
    window = bytearray(0x40)
    struct.pack_into("<H", window, 0x04, 0x2408)
    struct.pack_into("<I", window, 0x0C, P2_TEXT_AT + len(message))
    struct.pack_into("<hh", window, 0x20, *corner)
    struct.pack_into("<H", window, 0x28, pitch)
    return sparse({0x80018000: struct.pack("<I", 0xAC4A0010), 0x80020000: struct.pack("<I", 0x02603821),
                   0x80030000: struct.pack("<I", 0x8FB3002C), P2_SCENE: struct.pack("<I", P2_TEXT_AT),
                   P2_WINDOW: struct.pack("<I", P2_OBJECT_AT), P2_UP: struct.pack("<I", up),
                   P2_TEXT_AT: message + END + bytes(64), P2_OBJECT_AT: bytes(window)})


def run(*messages, **kwargs):
    r = rd.Reader(memory(up=0), platform="ps1", game_id="SLPS-02100",
                  data={"tbl": (ROOT / "games/ps1/SLPS-02100.tbl").read_bytes()})
    r.load(bundle(ROOT / "games/ps1/SLPS-02100.lua"), "SLPS-02100.lua")
    r.take()
    events = []
    for n, message in enumerate(messages, 1):
        r.read = memory(message, **kwargs)
        r.frame(n)
        events += [(kind, e) for kind, e in r.take() if kind in ("text", "layout")]
    return events


def test_cells_come_from_the_windows_record_at_its_own_place():
    events = run(p2_codes("なまえ") + NEWLINE + p2_codes("　あい"), corner=(20, 150), pitch=16)
    [(_, said), (_, layout)] = events
    assert said["text"] == "なまえ\nあい"
    assert layout["glyphs"] == [[20, 150, 12, 12], [32, 150, 12, 12], [44, 150, 12, 12], None,
                                [32, 166, 12, 12], [44, 166, 12, 12]]
    assert layout["box"] == [20, 150, 36, 28]


def test_nothing_is_laid_out_after_a_name_put_in_by_code():
    events = run(SPEAKER + NEWLINE + p2_codes("あい"), p2_codes("あ") + HERO + p2_codes("い"))
    assert [kind for kind, _ in events] == ["text", "text"]
