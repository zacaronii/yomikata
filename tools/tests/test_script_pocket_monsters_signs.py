"""The signs of Pocket Monsters' windows: 「」『』・… are codes 0x70-0x75 in all five cartridges' tables, and the
script says them (games/gbc/CGB-AAXJ.lua). The line is written for the test."""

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
GAMES = ["gb/GB-29D07340", "gb/GB-65EF364B", "gb/GB-923D46DD", "gbc/CGB-AAXJ", "gbc/CGB-AAUJ"]


@pytest.mark.parametrize("game", GAMES)
def test_the_signs_stand_together_in_each_table(game):
    lines = (ROOT / f"games/{game}.tbl").read_text(encoding="utf-8").splitlines()
    signs = [line for line in lines if line[:2] in ("70", "71", "72", "73", "74", "75")]
    assert signs == ["70=「", "71=」", "72=『", "73=』", "74=・", "75=…"]


def test_a_quoted_row_is_said_with_its_marks():
    tiles = bytearray(b"\x7f" * 360)                                          # the screen's tiles, 20 a row
    tiles[20 * 12], tiles[20 * 17] = 0x79, 0x7D                               # the window's left corners
    tiles[20 * 14 + 1:20 * 14 + 5] = b"\x70\x80\x81\x71"
    header = b"POKEMON_SLVAAXJ\x80" b"01\x03\x10\x05\x03\x00\x33\x00\x27"
    chunks = {0x0134: header, 0xC3A0: bytes(tiles)}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    table = (ROOT / "games/gbc/CGB-AAXJ.tbl").read_bytes()
    with rd.Reader(read, platform="gbc", game_id="CGB-AAXJ", data={"tbl": table}) as r:
        r.load(bundle(ROOT / "games/gbc/CGB-AAXJ.lua"), "CGB-AAXJ.lua")
        said = []
        for frame in range(1, 60):
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["「アイ」"]
