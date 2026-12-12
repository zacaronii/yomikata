"""yomikata.gfnt on a made-up font: a 16x8 texture of two 8x8 cells, 2 bits a pixel."""

import struct

import pytest

from yomikata import cli, gfnt


def made_up(cut: int = 0) -> bytes:
    """Cell 0 has a dot at (1, 2) in colour 1; cell 1 a dot at (7, 0) in colour 3."""
    width, height = 16, 8
    px = [0] * (width * height)
    px[2 * width + 1] = 1
    px[0 * width + 8 + 7] = 3
    tex = bytearray()
    for i in range(0, len(px), 4):
        tex.append(px[i] | px[i + 1] << 2 | px[i + 2] << 4 | px[i + 3] << 6)
    head = b"GFNT" + struct.pack("<I", 28 + len(tex) + 4) + b"1.01" + struct.pack("<4I", 2, 1, 0, 1)
    data = head + bytes(tex) + bytes(4)          # the size counts 4 bytes past the texture, as the real files
    return data[:len(data) - cut]


def test_cells_and_their_pixels():
    f = gfnt.parse(made_up())
    assert (f.width, f.height, f.bits, f.cells(8)) == (16, 8, 2, 2)
    assert f.glyph(0, 8)[2][1] == 1 and sum(map(sum, f.glyph(0, 8))) == 1
    assert f.glyph(1, 8)[0][7] == 3


def test_rows1_puts_ink_at_the_highest_bit_first():
    rows = gfnt.parse(made_up()).rows1(8)
    assert len(rows) == 16
    assert rows[2] == 0b01000000 and rows[8] == 0b00000001


def test_broken_files_are_refused():
    with pytest.raises(gfnt.GfntError):
        gfnt.parse(b"NOPE" + bytes(60))
    with pytest.raises(gfnt.GfntError):
        gfnt.parse(made_up(cut=4))
    with pytest.raises(gfnt.GfntError):
        gfnt.parse(made_up()).glyph(2, 8)


def test_the_command_writes_rows1(tmp_path, capsys):
    src = tmp_path / "font.gfnt"
    src.write_bytes(made_up())
    out = tmp_path / "font.rows1"
    assert cli.main(["gfnt", str(src), "--cell", "8", "--rows1", str(out)]) == 0
    assert out.read_bytes() == gfnt.parse(made_up()).rows1(8)
    assert '"cells": 2' in capsys.readouterr().out
