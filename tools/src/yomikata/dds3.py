"""Atlus's DDS3 disc layout (Shin Megami Tensei III: Nocturne, the Digital Devil Saga games; `yomikata dds3`): the
file tree in DDS3.DDT over DDS3.IMG, and the field packs (.LB) with the packing their entries use.

DDS3.DDT is a tree of 12-byte records: the offset of the name (a C string in the DDT), then for a file its first
sector in DDS3.IMG and its size, for a folder the offset of its first child's record and minus the count of its
children.

An .LB pack is entries one after another, each starting on a 64-byte boundary: a 16-byte header (a kind byte, a
packed flag, a 16-bit index, the entry's size with the header, a four-byte tag such as INF, BF, F1, F2 or TBN, and
the size unpacked), then the data. An entry of kind 255 tagged END0 ends the pack.

The packing: a control byte whose top three bits are the token's kind and whose low five bits its count (0: a
16-bit count follows): 0 that many bytes as they are; 1 that many zeros; 2 the next byte that many times; 3 a copy of
that many bytes from a byte's distance back (one byte); 4 the same with a 16-bit distance; 5 that many bytes, each
followed by a zero. Checked byte for byte against the loose copies of a field's files on Nocturne's disc
(f011_000.LB's INF, BF, NPL and WAP).

A room's F2 entry (FLD2) holds its nodes, 0x60 bytes each: a name of 16 bytes ("01eve_NN" an event's place,
"01d_NN" a door, "01pos_NN" a place to stand), then the place (x, y, z and a 1, floats), a turn (a quaternion) and
a scale. An event's node is run by the field script's procedure "RRR_01eve_NN" (RRR the room's number).
"""

from __future__ import annotations

import re
import struct
from dataclasses import dataclass


class Dds3Error(Exception):
    pass


@dataclass
class Entry:
    kind: int
    packed: bool
    index: int
    tag: str
    offset: int       # of the header, in the pack
    size: int         # with the header
    unpacked: int

    def data(self, pack: bytes) -> bytes:
        body = pack[self.offset + 16:self.offset + self.size]
        return unpack(body, self.unpacked) if self.packed else body[:self.unpacked]


def unpack(src: bytes, size: int) -> bytes:
    """An entry's data unpacked to `size` bytes."""
    out, i = bytearray(), 0
    try:
        while len(out) < size:
            c = src[i]
            i += 1
            kind, n = c >> 5, c & 31
            if n == 0:
                n = src[i] | src[i + 1] << 8
                i += 2
            if kind == 0:
                if i + n > len(src):
                    raise Dds3Error("a run of bytes past the data's end")
                out += src[i:i + n]
                i += n
            elif kind == 1:
                out += bytes(n)
            elif kind == 2:
                out += bytes([src[i]]) * n
                i += 1
            elif kind in (3, 4):
                if kind == 3:
                    back = src[i]
                    i += 1
                else:
                    back = src[i] | src[i + 1] << 8
                    i += 2
                if not 0 < back <= len(out):
                    raise Dds3Error(f"a copy from {back} back with {len(out)} bytes out")
                for _ in range(n):
                    out.append(out[-back])
            elif kind == 5:
                for _ in range(n):
                    out += bytes([src[i], 0])
                    i += 1
            else:
                raise Dds3Error(f"a token of kind {kind}")
    except IndexError:
        raise Dds3Error("the packed data ends early") from None
    if len(out) != size:
        raise Dds3Error(f"{len(out)} bytes unpacked, not {size}")
    return bytes(out)


def entries(pack: bytes) -> list[Entry]:
    """A field pack's entries, up to its END0."""
    out, o = [], 0
    while o + 16 <= len(pack):
        kind, packed, index, size = struct.unpack_from("<BBHI", pack, o)
        tag = pack[o + 8:o + 12].rstrip(b"\0").decode("ascii", "replace")
        if kind == 255 or tag == "END0":
            return out
        if size < 16 or o + size > len(pack):
            raise Dds3Error(f"an entry at {o:#x} of size {size:#x} runs past the pack")
        out.append(Entry(kind, bool(packed), index, tag, o, size, struct.unpack_from("<I", pack, o + 12)[0]))
        o = (o + size + 63) // 64 * 64
    raise Dds3Error("no END0: not a whole pack")


@dataclass
class Node:
    name: str
    at: int                                   # its offset in the FLD2
    place: tuple[float, float, float]


def nodes(fld2: bytes) -> list[Node]:
    """A room's named nodes in its FLD2 (an F2 entry unpacked): each name with its place."""
    if fld2[4:8] != b"FLD2":
        raise Dds3Error("not an FLD2: no magic at +4")
    out = []
    for m in re.finditer(rb"[0-9A-Za-z_]{3,15}\0", fld2):
        at = m.start()
        if at % 16 or at + 0x40 > len(fld2) or fld2[at + len(m.group()):at + 16].strip(b"\0"):
            continue
        x, y, z, w = struct.unpack_from("<4f", fld2, at + 16)
        scale = struct.unpack_from("<4f", fld2, at + 48)
        if w == 1.0 and all(abs(v - 1.0) < 1e-6 for v in scale[3:]) and all(abs(v) < 1e7 for v in (x, y, z)):
            out.append(Node(m.group()[:-1].decode(), at, (x, y, z)))
    return out


def tree(ddt: bytes) -> list[tuple[str, int, int]]:
    """The files in DDS3.DDT: (path, first sector in DDS3.IMG, size)."""
    out: list[tuple[str, int, int]] = []

    def name(at: int) -> str:
        end = ddt.find(b"\0", at)
        return ddt[at:end if end >= 0 else len(ddt)].decode("ascii", "replace")

    def walk(at: int, path: str, depth: int) -> None:
        if depth > 32 or at + 12 > len(ddt):
            raise Dds3Error("the tree is deeper or longer than the DDT")
        named, data, size = struct.unpack_from("<IIi", ddt, at)
        here = f"{path}/{name(named)}" if path else name(named)
        if size < 0:
            for k in range(-size):
                walk(data + 12 * k, here, depth + 1)
        else:
            out.append((here, data, size))

    walk(0, "", 0)
    return out
