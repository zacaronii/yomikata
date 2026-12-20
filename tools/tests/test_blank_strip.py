"""Every leading (Yarudora Vol. 1-3) or trailing (Shin Megami Tensei II) full-width blank is left out of what is said:
in a Lua pattern "\\u{3000}+" repeats only the blank's last byte, so it took off one blank of two. Invented lines."""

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
AT = 0x80188A00


def word(v: int) -> bytes:
    return struct.pack("<I", v)


def said(game: str, chunks: dict, frames: int = 40) -> list[str]:
    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    with rd.Reader(read, platform="ps1", game_id=game) as r:
        r.load(bundle(ROOT / f"games/ps1/{game}.lua"), f"{game}.lua")
        out = []
        for frame in range(1, frames):
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
        return out


def yarudora(build: dict, token: int, line: str, extra: dict | None = None) -> dict:
    """A line the game is typing at AT (TOKEN on it, TYPING two bytes in), with the build's two words."""
    chunks = {**{a: word(v) for a, v in build.items()}, token: word(AT), 0x801FFE00: word(AT + 2),
              AT: line.encode("cp932") + bytes(500)}
    chunks.update(extra or {})
    return chunks


LINE = "　　「そらだ」"


def test_yarudora_1_leaves_out_every_leading_blank():
    chunks = yarudora({0x80011EE0: 0x0C016C42, 0x80033708: 0x0C006201}, 0x8011EFE4, LINE)
    assert said("SCPS-10053", chunks) == ["「そらだ」"]


def test_yarudora_2_leaves_out_every_leading_blank():
    chunks = yarudora({0x80013124: 0x0C0049DD, 0x80038250: 0x0C00CE59}, 0x80121DE4, LINE,
                      {0x80094BD0: bytes(64 * 64)})
    assert said("SCPS-10056", chunks, 10) == ["「そらだ」"]


def test_yarudora_3_leaves_out_every_leading_blank():
    chunks = yarudora({0x800139B8: 0x0C004C02, 0x80039BCC: 0x0C00D571}, 0x80128E18, LINE)
    assert said("SCPS-10067", chunks, 10) == ["「そらだ」"]


def test_shin_megami_tensei_2_leaves_out_every_trailing_blank():
    smt2 = pytest.importorskip("test_script_smt2_layout")
    texts, _ = smt2.run(smt2.typing([[(0, "甲"), (9, "　"), (18, "　")]]))
    assert [t["text"] for t in texts] == ["甲"]
