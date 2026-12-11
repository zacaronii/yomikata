"""CRI Middleware's archives (`yomikata cpk`): @UTF tables, CPK archives' file lists, and CRILAYLA compression, as
on many PSP, PS2 and other discs (428: Fuusa Sareta Shibuya de keeps its story in scriptdatafilechunk.cpk).

An @UTF table: "@UTF", the table's size (big-endian, as every number in it), then from its start + 8 the offsets of
its rows, its strings and its data, its name's offset in the strings, the counts of columns (16 bits) and the row's
length (16 bits), and the count of rows. A column is a byte of flags (the high nibble: 0x10 nothing stored, 0x30 one
value for every row, stored after the column, 0x50 a value in each row; the low nibble the type: 0 to 7 whole
numbers of 1, 2, 4 and 8 bytes, unsigned then signed, 8 a float, 0xA a string's offset, 0xB a piece of data's
offset and size) and its name's offset.

A CPK starts "CPK " and a 16-byte header, then an @UTF table of one row (TocOffset, ContentOffset, ...). The table of
contents ("TOC ") is at TocOffset: an @UTF table with a row for each file (DirName, FileName, FileSize, ExtractSize,
FileOffset); a file's bytes start at FileOffset from the TOC's place (or from ContentOffset, when that is earlier).

CRILAYLA: "CRILAYLA", the size unpacked (32-bit, little-endian), the offset of the first 0x100 bytes (kept as they
are, after the packed data and 0x10 bytes on), then the packed data, read as a stream of bits from its end towards its
start: a 0 bit and 8 bits make a byte; a 1 bit, 13 bits (a distance, + 3) and a length (+ 3, from 2, 3, 5 and 8
bits, each read while the last was all ones, then 8 bits at a time while they are 255) copy from what was written,
the output also filled from its end.
"""

from __future__ import annotations

import struct
from dataclasses import dataclass


class CriError(Exception):
    pass


_WHOLE = {0: ">B", 1: ">b", 2: ">H", 3: ">h", 4: ">I", 5: ">i", 6: ">Q", 7: ">q", 8: ">f"}


def utf_table(data: bytes, at: int = 0) -> list[dict]:
    """The rows of the @UTF table at `at`, each a dict of its columns (strings as text, data as bytes)."""
    if data[at:at + 4] != b"@UTF":
        raise CriError(f"no @UTF table at {at:#x}")
    base = at + 8
    rows_at, strings_at, data_at, _name, columns, row_length, count = struct.unpack_from(">IIIIHHI", data, base)
    strings, blobs = base + strings_at, base + data_at

    def string(offset: int) -> str:
        start = strings + offset
        end = data.find(b"\0", start)
        return data[start:end].decode("cp932", "replace")

    def value(kind: int, where: int) -> tuple[object, int]:
        if kind in _WHOLE:
            fmt = _WHOLE[kind]
            return struct.unpack_from(fmt, data, where)[0], struct.calcsize(fmt)
        if kind == 0xA:
            return string(struct.unpack_from(">I", data, where)[0]), 4
        if kind == 0xB:
            offset, size = struct.unpack_from(">II", data, where)
            return data[blobs + offset:blobs + offset + size], 8
        raise CriError(f"a column of type {kind:#x}")

    cols, o = [], base + 24
    for _ in range(columns):
        flags, name_at = struct.unpack_from(">BI", data, o)
        o += 5
        storage, kind = flags & 0xF0, flags & 0x0F
        constant = None
        if storage == 0x30:
            constant, size = value(kind, o)
            o += size
        elif storage not in (0x10, 0x50):
            raise CriError(f"a column stored as {storage:#x}")
        cols.append((string(name_at), storage, kind, constant))
    out = []
    for r in range(count):
        o, row = base + rows_at + r * row_length, {}
        for name, storage, kind, constant in cols:
            if storage == 0x50:
                row[name], size = value(kind, o)
                o += size
            else:
                row[name] = constant
        out.append(row)
    return out


@dataclass
class CpkFile:
    path: str
    offset: int        # in the archive
    size: int          # as stored
    extract_size: int  # unpacked


def cpk_files(cpk: bytes) -> list[CpkFile]:
    """A CPK archive's files, from its table of contents."""
    if cpk[:4] != b"CPK ":
        raise CriError("not a CPK: no 'CPK ' at its start")
    header = utf_table(cpk, 0x10)[0]
    toc = header.get("TocOffset")
    if not toc:
        raise CriError("the CPK has no table of contents (TocOffset)")
    base = min(toc, header.get("ContentOffset") or toc)
    out = []
    for row in utf_table(cpk, toc + 0x10):
        path = "/".join(p for p in (row.get("DirName") or "", row.get("FileName") or "") if p)
        out.append(CpkFile(path, base + row["FileOffset"], row["FileSize"], row.get("ExtractSize") or row["FileSize"]))
    return out


def cpk_read(cpk: bytes, f: CpkFile) -> bytes:
    """A file's bytes, unpacked when they are CRILAYLA."""
    raw = cpk[f.offset:f.offset + f.size]
    return crilayla(raw) if raw[:8] == b"CRILAYLA" else raw


def crilayla(src: bytes) -> bytes:
    """CRILAYLA unpacked: the 0x100 bytes kept as they are, then the rest."""
    if src[:8] != b"CRILAYLA":
        raise CriError("no CRILAYLA")
    size, head_at = struct.unpack_from("<II", src, 8)
    head = src[head_at + 0x10:head_at + 0x110]
    if len(head) != 0x100:
        raise CriError("the kept 0x100 bytes run past the data's end")
    out = bytearray(size)
    pos, pool, left = head_at + 0x10 - 1, 0, 0

    def bits(n: int) -> int:
        nonlocal pos, pool, left
        got = 0
        for _ in range(n):
            if left == 0:
                if pos < 0x10:
                    raise CriError("the packed data ends early")
                pool, left, pos = src[pos], 8, pos - 1
            left -= 1
            got = got << 1 | (pool >> left) & 1
        return got

    written = 0
    while written < size:
        if bits(1):
            back = size - 1 - written + bits(13) + 3
            length = 3
            for width in (2, 3, 5, 8):
                part = bits(width)
                length += part
                if part != (1 << width) - 1:
                    break
            else:
                while True:
                    part = bits(8)
                    length += part
                    if part != 255:
                        break
            for _ in range(length):
                if back >= size or written >= size:
                    raise CriError("a copy from past the end")
                out[size - 1 - written] = out[back]
                back -= 1
                written += 1
        else:
            out[size - 1 - written] = bits(8)
            written += 1
    return bytes(head) + bytes(out)
