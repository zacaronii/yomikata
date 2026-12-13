"""Mother 2's script while the message window isn't there: as the game starts, its memory still zero, and with a slot
that holds another window. The lines are made up."""

import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
TABLE = (ROOT / "tables/sfc/SHVC-MB.tbl").read_bytes()
CELL = {ch: struct.unpack("<H", code)[0] for code, ch in reversed(tbl.parse(TABLE.decode()).chars.items())}
BASE, SLOT_OF, OWNERS, BUFFERS = 0x7E0000, 0x8C26, 0x89C6, 0x61F6
CARTRIDGE = {0xC0FFC0: b"MOTHER-2", 0xC0FFDC: b"\x3C\x5D\xC3\xA2"}


class Game:
    """A start at power-on, on a host that gives the cartridge: the script loads before the game has set anything."""
    def __init__(self):
        self.ram, self.frame = bytearray(0x20000), 0
        self.r = rd.Reader(self.read, platform="sfc", game_id="SHVC-MB", data={"tbl": TABLE})
        self.r.load(bundle(ROOT / "games/sfc/SHVC-MB.lua"), "SHVC-MB.lua")

    def read(self, a, n):
        if a in CARTRIDGE:
            return CARTRIDGE[a][:n]
        return bytes(self.ram[a - BASE:a - BASE + n]) if BASE <= a and a + n <= BASE + len(self.ram) else b""

    def put(self, at, *words):
        struct.pack_into(f"<{len(words)}H", self.ram, at, *words)

    def window(self, slot, owner, row):
        self.put(SLOT_OF, *[0xFFFF] * 8)
        self.put(SLOT_OF + 2, slot)
        self.put(OWNERS + 0x4C * slot, owner)
        self.put(BUFFERS + 0x3F0 * slot, *[CELL["　"]] * (0x3F0 // 2))
        self.put(BUFFERS + 0x3F0 * slot, *[c if isinstance(c, int) else CELL[c] for c in row])

    def run(self, frames=40):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        return [(k, e.get("text")) for k, e in self.r.take() if k in ("text", "layout")]


@pytest.mark.parametrize("byte", [0x00, 0x55, 0xFF])
def test_memory_the_game_has_not_set_up_says_nothing(byte):
    g = Game()
    g.ram[:] = bytes([byte]) * len(g.ram)
    assert g.run() == []
    g.window(2, 1, "◆はれた。")
    assert ("text", "◆はれた。") in g.run()                     # the first message after it is said


@pytest.mark.parametrize("owner", [0, 2, 0xFFFF])
def test_a_slot_whose_record_names_another_window_says_nothing(owner):
    g = Game()
    g.window(3, owner, "◆はれた。")
    assert g.run() == []


def test_a_line_with_unknown_marks_in_it_is_still_said():
    g = Game()
    g.window(0, 1, ["◆", "は", 0x3FF, "た"])
    assert ("text", "◆は�た") in g.run()
    g.window(0, 1, [0x3FF] * 3)                                # nor is a row of them alone left out
    assert ("text", "�" * 3) in g.run()
