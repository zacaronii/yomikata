"""Shin Megami Tensei III: Nocturne's reader: a field's window that closes and opens again with the same page says it
again; the event window, which keeps its last page up by its words, doesn't. Every line here is invented."""

import struct
from pathlib import Path

import pytest

from yomikata import reader as rd, tbl
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SECTION, EVENT, FIELD, LIST = 0x1200000, 0x0119EE00, 0x01448700, 0x0054AC48


class Game:
    def __init__(self):
        self.ram, self.frame = bytearray(0x2000000), 0
        self.word(0x00101000, 0x240F0001), self.word(0x00120000, 0x2465E078)
        table = ROOT / "games/ps2/SLPM-65242.tbl"
        codes = {v: k for k, v in tbl.load([table]).chars.items()}
        self.ram[SECTION + 8:SECTION + 12] = b"MSG1"
        self.word(SECTION + 0x18, 2)
        self.word(SECTION + 0x20, 0, SECTION + 0x200, 1, SECTION + 0x300)
        struct.pack_into("<2HI", self.ram, SECTION + 0x200 + 24, 1, 0xFFFF, SECTION + 0x400)
        struct.pack_into("<2H3I", self.ram, SECTION + 0x300 + 24, 0, 2, 0, SECTION + 0x480, SECTION + 0x4C0)
        for at, text in ((0x400, "あめがくる"), (0x480, "はい"), (0x4C0, "いいえ")):
            line = b"".join(codes[c] for c in text) + b"\0"
            self.ram[SECTION + at:SECTION + at + len(line)] = line
        self.r = rd.Reader(lambda a, n: bytes(self.ram[a:a + n]) if a + n <= len(self.ram) else b"", platform="ps2",
                           game_id="SLPM-65242", data={"tbl": table.read_bytes()})
        self.r.load(bundle(ROOT / "games/ps2/SLPM-65242.lua"), "SLPM-65242.lua")

    def word(self, at, *values):
        struct.pack_into(f"<{len(values)}I", self.ram, at, *values)

    def window(self, at, up=4, page=0, answers=0):
        top = 0x920 if answers else 0xA20
        self.word(at, 0x202200 | up, SECTION, 0, 0x00FFFFF0, 0, 0x430, top, 0, 0, 0x4B0, top + 0xD8, SECTION + 0x200)
        struct.pack_into("<2H", self.ram, at + 0x3C, page, 1)
        struct.pack_into("<2H", self.ram, at + 0x54, 0, answers)

    def listed(self, window):
        self.word(LIST + 0x14 * 9 + 4, window)

    def run(self, frames=25):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        return [(e["channel"], e["text"]) for e in self.r.take("text")]


@pytest.mark.parametrize("close", ["gone from the list", "no message"])
def test_a_field_s_one_page_is_said_at_each_talk(close):
    g = Game()
    for _ in range(2):
        g.window(FIELD), g.listed(FIELD)
        assert g.run() == [("dialogue", "あめがくる")] and g.run() == []
        if close == "no message":
            g.word(FIELD + 0x2C, 0)
        else:
            g.listed(0)
        assert g.run(2) == []


def test_a_choice_asked_again_at_once_is_said_again():
    g = Game()
    for _ in range(2):
        g.window(FIELD, 0x24, 1, answers=2), g.listed(FIELD)
        assert g.run() == [("choice", "はい\nいいえ\nあめがくる")]
        g.listed(0)
        g.run(1)


def test_the_event_window_keeps_its_last_page_unsaid():
    g = Game()
    g.window(EVENT)
    assert g.run() == [("dialogue", "あめがくる")]
    g.window(FIELD, up=3), g.listed(FIELD)
    g.run()
    g.listed(0)
    assert g.run() == []
