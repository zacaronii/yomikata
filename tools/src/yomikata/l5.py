"""Level-5's 3DS formats (`yomikata l5`): its compression, its archives (XFSA and ARC0, .fa) and its compiled scripts (XSEQ,
.xq/.xs), for the Layton games and others of the maker's.

Compression: a 32-bit head, (the size unpacked << 3) | the method; 0 stored, 1 LZ10, 2 and 3 Huffman of 4 and
8 bits, 4 RLE, each as Nintendo's own after the head.

An XFSA archive: "XFSA", then the offsets of its directories, their hashes, its files and its names, and of the
files' data (from the archive's start); each table compressed. A directory is 16 bytes: a hash, a word with its
file count (>> 14) and its first file's index (& 0x3FFF), the offset its files' names start at (16 bits), and its
own name's offset (the last word's high half). A file is 12 bytes: a hash, a word with its data's offset from the
data's start ((& 0x3FFFFFF) << 4) and the top 6 bits of its name's offset, and a word with its size (& 0x7FFFFF)
and the name's low 9 bits (>> 23), from its directory's names.

An ARC0 archive (the later games: Layton Kyouju to Choubunmei A no Isan): "ARC0", the same five offsets, then the
counts of directories (16 bits), of their hashes (16 bits) and of files (32 bits). A directory is 20 bytes: a hash,
its first sub-directory and their count, its first file and their count (16 bits each), where its files' names
start in the name table, and where its own name is. A file is 16: a hash, its name's offset from its directory's
names, its data's offset from the data's start, and its size.

An XSEQ script: "XSEQ", then, as 16-bit numbers, its functions' count and offset, its jumps' offset and count,
its instructions' offset and count, its arguments' offset and count, a zero, and its strings' offset (offsets
in 4-byte units); each table compressed. A function is 20 bytes: its name's offset in the strings, a hash, a
number of its own, its first instruction, its instructions' count, and three numbers more. An instruction is 12:
its first argument, its arguments' count, the slot its result goes to, its kind, and a zero. An argument is 8: a
type (1 a whole number, 2 and 3 a float, 4 and 25 a slot, 24 a string's offset) and a value.
"""

from __future__ import annotations

import fnmatch
import struct
from dataclasses import dataclass


class L5Error(ValueError):
    pass


def _lz10(src: bytes, size: int) -> bytes:
    out, pos = bytearray(), 4
    while len(out) < size:
        flags = src[pos]
        pos += 1
        for bit in range(8):
            if len(out) >= size:
                break
            if flags & (0x80 >> bit):
                b1, b2 = src[pos], src[pos + 1]
                pos += 2
                back = ((b1 & 0xF) << 8 | b2) + 1
                if back > len(out):
                    raise L5Error("LZ10 refers back before the start")
                for _ in range((b1 >> 4) + 3):
                    out.append(out[-back])
            else:
                out.append(src[pos])
                pos += 1
    return bytes(out[:size])


def _huffman(src: bytes, size: int, bits: int) -> bytes:
    pos = 4
    tree = src[pos: pos + (src[pos] + 1) * 2]
    pos += len(tree)
    out, half, node = bytearray(), [], 1
    while len(out) < size:
        word, = struct.unpack_from("<I", src, pos)
        pos += 4
        for i in range(31, -1, -1):
            b = (word >> i) & 1
            flags = tree[node]
            child = (node & ~1) + (flags & 0x3F) * 2 + 2 + b
            if not flags & (0x80 >> b):
                node = child
                continue
            value, node = tree[child], 1
            if bits == 8:
                out.append(value)
            else:
                half.append(value & 0xF)
                if len(half) == 2:
                    out.append(half[0] | half[1] << 4)
                    half = []
            if len(out) >= size:
                break
    return bytes(out[:size])


def _rle(src: bytes, size: int) -> bytes:
    out, pos = bytearray(), 4
    while len(out) < size:
        flag = src[pos]
        pos += 1
        if flag & 0x80:
            out += bytes([src[pos]]) * ((flag & 0x7F) + 3)
            pos += 1
        else:
            out += src[pos: pos + (flag & 0x7F) + 1]
            pos += (flag & 0x7F) + 1
    return bytes(out[:size])


def decompress(src: bytes) -> bytes:
    """A block of Level-5's compression, from its head on."""
    if len(src) < 4:
        raise L5Error("no head")
    head, = struct.unpack_from("<I", src, 0)
    method, size = head & 7, head >> 3
    try:
        if method == 0:
            return bytes(src[4: 4 + size])
        if method == 1:
            return _lz10(src, size)
        if method in (2, 3):
            return _huffman(src, size, 4 if method == 2 else 8)
        if method == 4:
            return _rle(src, size)
    except (IndexError, struct.error):
        raise L5Error("the block ends early") from None
    raise L5Error(f"compression method {method} isn't known")


@dataclass
class Entry:
    path: str
    offset: int        # from the archive's start
    size: int


def _cstr(table: bytes, at: int) -> str:
    end = table.find(b"\0", at)
    return table[at: end if end >= 0 else len(table)].decode("shift_jis", errors="replace")


def xfsa(read) -> list[Entry]:
    """An XFSA archive's files, given read(offset, size) over the archive."""
    head = read(0, 0x24)
    if head[:4] != b"XFSA":
        raise L5Error("not an XFSA archive")
    dirs_at, _, files_at, names_at, data_at = struct.unpack_from("<5I", head, 4)
    blob = read(0, data_at)
    dirs, files, names = decompress(blob[dirs_at:]), decompress(blob[files_at:]), decompress(blob[names_at:])
    out = []
    for i in range(0, len(dirs) - 15, 16):
        _, a, b, c = struct.unpack_from("<IIII", dirs, i)
        folder = _cstr(names, c >> 16)
        names0 = b & 0xFFFF
        for k in range(a & 0x3FFF, (a & 0x3FFF) + (a >> 14)):
            _, t1, t2 = struct.unpack_from("<III", files, 12 * k)
            name = _cstr(names, names0 + ((t1 >> 26) << 9 | t2 >> 23))
            out.append(Entry(folder + name, data_at + ((t1 & 0x3FFFFFF) << 4), t2 & 0x7FFFFF))
    return out


def arc0(read) -> list[Entry]:
    """An ARC0 archive's files (the later Level-5 archive: Layton Kyouju to Choubunmei A no Isan), given
    read(offset, size) over the archive. The header gives the tables' offsets (directories, their hashes, files,
    names) and the data's, then the counts; each table is packed as the rest. A directory is 20 bytes (its
    hash, its first sub-directory and count, its first file and count, where its files' names start and where
    its own name is, in the name table); a file 16 (its hash, its name from its directory's names, its data's
    offset from the data's, its size)."""
    head = read(0, 0x24)
    if head[:4] != b"ARC0":
        raise L5Error("not an ARC0 archive")
    dirs_at, hashes_at, files_at, names_at, data_at = struct.unpack_from("<5I", head, 4)
    count_dirs, _, count_files = struct.unpack_from("<HHI", head, 0x18)
    blob = read(0, data_at)
    dirs = decompress(blob[dirs_at: hashes_at])
    files = decompress(blob[files_at: names_at])
    names = decompress(blob[names_at: data_at])
    if len(dirs) < 20 * count_dirs or len(files) < 16 * count_files:
        raise L5Error("the ARC0 tables are shorter than their counts")
    out = []
    for k in range(count_dirs):
        _, _, _, first, count, names0, own = struct.unpack_from("<IHHHHII", dirs, 20 * k)
        folder = _cstr(names, own)
        for j in range(first, first + count):
            _, name_at, offset, size = struct.unpack_from("<IIII", files, 16 * j)
            out.append(Entry(folder + _cstr(names, names0 + name_at), data_at + offset, size))
    return out


def archive(read) -> list[Entry]:
    """The files of a Level-5 archive of either kind, XFSA or ARC0, by its first four bytes."""
    magic = read(0, 4)
    if magic == b"XFSA":
        return xfsa(read)
    if magic == b"ARC0":
        return arc0(read)
    raise L5Error("not a Level-5 archive (XFSA or ARC0)")


@dataclass
class Function:
    name: str
    first: int
    count: int


@dataclass
class Script:
    functions: list[Function]
    instructions: list[tuple[int, int, int, int]]     # first argument, count, result slot, kind
    arguments: list[tuple[int, int]]                    # type, value
    strings: bytes

    def argument(self, k: int) -> str:
        kind, value = self.arguments[k]
        if kind == 24:
            return repr(_cstr(self.strings, value))
        if kind == 1:
            return str(value - (1 << 32) if value >= 0x80000000 else value)
        if kind in (2, 3):
            return f"{struct.unpack('<f', struct.pack('<I', value))[0]:g}f"
        if kind in (4, 25):
            return f"${value}"
        return f"<{kind}:{value}>"

    def listing(self, only: list[str] | None = None) -> list[str]:
        lines = []
        for f in sorted(self.functions, key=lambda f: f.first):
            if only and not any(fnmatch.fnmatchcase(f.name, p) for p in only):
                continue
            lines.append(f"{f.name}:")
            for k in range(f.first, min(f.first + f.count, len(self.instructions))):
                first, n, slot, kind = self.instructions[k]
                lines.append(f"  {k:5d}  op{kind:<6d} ${slot:<6d} " + ", ".join(self.argument(j) for j in range(first, first + n)))
        return lines


def xseq(data: bytes) -> Script:
    """A compiled XSEQ script (.xq/.xs) of Level-5's."""
    if data[:4] not in (b"XSEQ", b"XSCR"):
        raise L5Error("not an XSEQ script")
    f_n, f_at, j_at, _, i_at, i_n, a_at, a_n, _, s_at = struct.unpack_from("<10H", data, 4)
    functions_raw = decompress(data[f_at * 4:])
    instructions_raw = decompress(data[i_at * 4:])
    arguments_raw = decompress(data[a_at * 4:])
    strings = decompress(data[s_at * 4:])
    functions = []
    for i in range(min(f_n, len(functions_raw) // 20)):
        name_at, _, _, first, count = struct.unpack_from("<IIHHH", functions_raw, 20 * i)
        functions.append(Function(_cstr(strings, name_at), first, count))
    instructions = [struct.unpack_from("<HHHH", instructions_raw, 12 * i) for i in range(min(i_n, len(instructions_raw) // 12))]
    arguments = [struct.unpack_from("<II", arguments_raw, 8 * i) for i in range(min(a_n, len(arguments_raw) // 8))]
    return Script(functions, instructions, arguments, strings)
