"""Atlus's GFNT fonts on the DS (Shin Megami Tensei: Strange Journey's Data/Tex/Font): a texture of glyphs.

A GFNT file is a 28-byte header and one texture (the file's size counts 4 bytes past it). The header: "GFNT", the file's size (32 bits), "1.01", then
32-bit words: the texture's bits a pixel as the DS's texture format numbers them (2: four colours, 2 bits a
pixel), its width and its height as the DS's size codes (8 << n pixels: 6 is 512), and a 1. The texture is the
DS's: rows from the top, pixels from the left, each byte's lowest bits first. The glyphs stand in square cells
on a grid from the top left, row by row (Strange Journey's 10x10 font: 51 cells a row, 2,601 cells), and a
message's character code is its glyph's cell number.

`rows1` writes the glyphs in the form `yomikata rom-font` and `font-read` call rows1 (each row a bit a pixel,
leftmost the highest, in whole bytes), so the font can be drawn as sheets and read into a table there.
Read off Strange Journey's own font file; nothing of a game is kept here.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass

HEAD = 28
BITS = {2: 2, 3: 4, 4: 8}          # the DS's texture formats: four, sixteen and 256 colours


class GfntError(Exception):
    pass


@dataclass
class Gfnt:
    width: int
    height: int
    bits: int
    pixels: bytes

    def pixel(self, x: int, y: int) -> int:
        p = y * self.width + x
        per = 8 // self.bits
        return (self.pixels[p // per] >> (self.bits * (p % per))) & ((1 << self.bits) - 1)

    def cells(self, size: int) -> int:
        return (self.width // size) * (self.height // size)

    def glyph(self, number: int, size: int) -> list[list[int]]:
        """The cell's pixels, row by row (0 is no ink)."""
        across = self.width // size
        if not 0 <= number < self.cells(size):
            raise GfntError(f"no cell {number}: {self.cells(size)} cells of {size}")
        x0, y0 = (number % across) * size, (number // across) * size
        return [[self.pixel(x0 + x, y0 + y) for x in range(size)] for y in range(size)]

    def rows1(self, size: int) -> bytes:
        """Every cell's glyph, ink as 1, each row in whole bytes (leftmost pixel the highest bit)."""
        per_row = (size + 7) // 8
        out = bytearray()
        for n in range(self.cells(size)):
            for row in self.glyph(n, size):
                value = 0
                for x, v in enumerate(row):
                    if v:
                        value |= 1 << (per_row * 8 - 1 - x)
                out += value.to_bytes(per_row, "big")
        return bytes(out)


def parse(data: bytes) -> Gfnt:
    if len(data) < HEAD or data[:4] != b"GFNT" or data[8:12] != b"1.01":
        raise GfntError("not a GFNT font (no GFNT 1.01 header)")
    size, = struct.unpack_from("<I", data, 4)
    form, w, h = struct.unpack_from("<3I", data, 12)
    if form not in BITS:
        raise GfntError(f"a texture format this doesn't read: {form}")
    if size > len(data):
        raise GfntError(f"the file is cut short: {len(data)} bytes of {size}")
    width, height, bits = 8 << w, 8 << h, BITS[form]
    need = width * height * bits // 8
    pixels = data[HEAD:HEAD + need]
    if len(pixels) < need:
        raise GfntError(f"the texture is cut short: {len(pixels)} bytes of {need}")
    return Gfnt(width, height, bits, pixels)
