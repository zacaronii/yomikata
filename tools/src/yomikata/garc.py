"""Game Freak's archives on the 3DS (`yomikata garc`): GARC, as Pokémon X and Y keep their data in the RomFS's
numbered a/0/0/0 … files, listed and taken out, their LZ11 packing undone on asking.

A GARC is "CRAG" (little-endian "GARC"), its header's size (0x1C), a byte-order mark, a version, a count of
sections (4), the data's offset and the archive's size; then three sections, each with its own magic and size:
FATO ("OTAF": a count of files, two bytes of padding, and each file's entry's offset in FATB's table), FATB
("BTAF": a count, then the entries: a 32-bit mask of which sub-files the file has, and for each the start, end
and length of its data from the data's offset), and FIMB ("BMIF": the data). A file is most often one sub-file
(the mask 1); a file of several (a language each, say) gives each as <file>.<bit>.

Pokémon X and Y's zones (a/0/1/2) are each a "ZO" container: "ZO", a count of sections, and their offsets. The
second section is the zone's entities: its length, then the counts of its furniture (0x14 bytes each), people
(0x30), warps (0x18) and triggers, then those records in that order. A warp is twelve 16-bit numbers: the zone
and the warp it leads to (the third and fourth), and where it stands (the seventh to ninth: z, the height
(signed), x), in the units of the player's own place in memory (floats, a tile 18 apart): the bedroom's stairs at
x 279, z 63, the player on the landing beside them at x 279, z 243.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass


class GarcError(ValueError):
    pass


@dataclass
class Entry:
    index: int        # the file's number in the archive
    sub: int          # which of its sub-files (a bit of its mask)
    offset: int       # from the archive's start
    size: int

    @property
    def name(self) -> str:
        return f"{self.index}" if self.sub == 0 else f"{self.index}.{self.sub}"


def entries(data: bytes) -> list[Entry]:
    """The sub-files of a GARC archive held whole in `data`."""
    if len(data) < 0x1C or data[:4] != b"CRAG":
        raise GarcError("not a GARC archive")
    head, = struct.unpack_from("<I", data, 4)
    data_at, = struct.unpack_from("<I", data, 0x10)
    fato = head
    if data[fato: fato + 4] != b"OTAF":
        raise GarcError("no FATO section after the header")
    fato_size, count = struct.unpack_from("<IH", data, fato + 4)
    offsets = struct.unpack_from(f"<{count}I", data, fato + 0xC)
    fatb = fato + fato_size
    if data[fatb: fatb + 4] != b"BTAF":
        raise GarcError("no FATB section after FATO")
    table = fatb + 0xC
    out = []
    for index, rel in enumerate(offsets):
        at = table + rel
        mask, = struct.unpack_from("<I", data, at)
        at += 4
        for bit in range(32):
            if mask & (1 << bit):
                start, end, length = struct.unpack_from("<III", data, at)
                at += 12
                if data_at + end > len(data) or end < start:
                    raise GarcError(f"file {index} runs past the archive")
                out.append(Entry(index, bit, data_at + start, length))
    return out


def unpacked(data: bytes) -> bytes:
    """A sub-file's bytes with an LZ11 packing undone, when it is one; else as it is."""
    from . import nitro
    if data[:1] == b"\x11" and nitro.packing(data) == "lz11":
        return nitro.lz11(data)[0]
    return data


@dataclass
class Warp:
    zone: int         # the zone it stands in
    index: int        # its number among that zone's warps
    to_zone: int
    to_warp: int
    x: int
    height: int
    z: int


def zone_warps(zone: int, data: bytes) -> list[Warp]:
    """The warps of a zone of Pokémon X and Y, from its "ZO" container (unpacked)."""
    if data[:2] != b"ZO":
        raise GarcError(f"zone {zone} isn't a ZO container")
    count, = struct.unpack_from("<H", data, 2)
    if count < 2:
        return []
    starts = struct.unpack_from(f"<{count + 1}I", data, 4)
    ent = data[starts[1]: starts[2]]
    if len(ent) < 8:
        return []
    furniture, people, warps = ent[4], ent[5], ent[6]
    at = 8 + furniture * 0x14 + people * 0x30
    out = []
    for k in range(warps):
        if at + 0x18 * (k + 1) > len(ent):
            raise GarcError(f"zone {zone}'s warps run past its section")
        w = struct.unpack_from("<12H", ent, at + 0x18 * k)
        out.append(Warp(zone, k, w[2], w[3], w[8], w[7] - 0x10000 if w[7] >= 0x8000 else w[7], w[6]))
    return out
