"""Shin Megami Tensei's script (games/sfc/SFC-56A9AAB6.lua): the publisher's logo at power-on goes through the same
list of writes with bare cells (no attributes), and isn't text."""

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


def memory(writes):
    chunks = {0x7E0100: bytes(2) + writes + bytes(160),
              0x00FFC0: b"DIGITAL DEVIL STORY  " + bytes(7) + bytes.fromhex("8b5274ad")}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def write(where, cells):
    return (struct.pack(f"<HH{len(cells)}H", where, len(cells), *cells)
            + struct.pack(f"<HH{len(cells)}H", where - 0x20, len(cells), *([0x20CF] * len(cells))))


def test_bare_cells_are_a_picture_and_a_row_with_attributes_is_text():
    logo = write(0x3146, [0x0000, 0x0001, 0x000C, 0x000D])         # tiles of a picture: no attributes
    row = write(0x71C4, [0x2000 | 0x2A, 0x2000 | 0x34])             # か た, as the game writes text
    moments = [logo] * 4 + [row] * 3
    with rd.Reader(memory(b""), platform="sfc", game_id="SFC-56A9AAB6", data={"tbl": b"# made up\n"}) as r:
        r.load(bundle(ROOT / "games/sfc/SFC-56A9AAB6.lua"), "SFC-56A9AAB6.lua")
        said = []
        for frame, writes in enumerate(moments, 1):
            r.read = memory(writes)
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["かた"]
