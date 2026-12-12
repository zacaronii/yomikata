"""yomikata.cri on made-up data: an @UTF table, a CPK's files and CRILAYLA packing. No game's bytes are here."""

import json
import struct

import pytest

from yomikata import cli, cri


def utf(columns, rows, name="T"):
    """A made-up @UTF table: columns as (name, flags, constant or None); rows as lists of per-row values."""
    strings = bytearray(b"<NULL>\0")

    def s(text):
        at = len(strings)
        strings.extend(text.encode() + b"\0")
        return at
    name_at = s(name)
    spec = bytearray()
    fmts = {0x0: ">B", 0x2: ">H", 0x4: ">I", 0x6: ">Q"}
    for col, flags, constant in columns:
        spec += struct.pack(">BI", flags, s(col))
        if flags & 0xF0 == 0x30:
            spec += struct.pack(fmts[flags & 0x0F], constant) if flags & 0x0F != 0xA else struct.pack(">I", s(constant))
    body = bytearray()
    for row in rows:
        for (col, flags, _), v in zip([c for c in columns if c[1] & 0xF0 == 0x50], row):
            body += struct.pack(">I", s(v)) if flags & 0x0F == 0xA else struct.pack(fmts[flags & 0x0F], v)
    row_length = len(body) // max(1, len(rows))
    rows_at = 24 + len(spec)
    strings_at = rows_at + len(body)
    data_at = strings_at + len(strings)
    head = struct.pack(">IIIIHHI", rows_at, strings_at, data_at, name_at, len(columns), row_length, len(rows))
    table = head + spec + body + strings
    return b"@UTF" + struct.pack(">I", len(table)) + table


def test_a_utf_tables_rows():
    t = utf([("Name", 0x5A, None), ("Size", 0x54, None), ("Kind", 0x32, 7), ("Gone", 0x14, None)],
            [["a.bin", 10], ["b.bin", 20]])
    assert cri.utf_table(t) == [{"Name": "a.bin", "Size": 10, "Kind": 7, "Gone": None},
                                {"Name": "b.bin", "Size": 20, "Kind": 7, "Gone": None}]
    with pytest.raises(cri.CriError):
        cri.utf_table(b"nothing here")


def pack_literals_then_copy(plain: bytes) -> bytes:
    """CRILAYLA of `plain` (more than 0x100 bytes): its first 0x100 kept, the rest's last 8 bytes as literals and the
    rest before them as one copy from 8 further on when it repeats them (the test's data does)."""
    head, rest = plain[:0x100], plain[0x100:]
    bits = ""
    for b in reversed(rest[-8:]):
        bits += "0" + format(b, "08b")
    n = len(rest) - 8                                       # copied: a distance of 8 back (13 bits: 8 - 3)
    length = n - 3
    bits += "1" + format(8 - 3, "013b")
    for width in (2, 3, 5, 8):
        part = min(length, (1 << width) - 1)
        bits += format(part, f"0{width}b")
        length -= part
        if part != (1 << width) - 1:
            break
    else:
        while True:
            part = min(length, 255)
            bits += format(part, "08b")
            length -= part
            if part != 255:
                break
    bits += "0" * (-len(bits) % 8)
    stream = bytes(int(bits[i:i + 8], 2) for i in range(0, len(bits), 8))[::-1]
    return b"CRILAYLA" + struct.pack("<II", len(rest), len(stream)) + stream + head


def test_crilayla():
    plain = bytes(range(256)) + b"abcdefgh" * 6
    assert cri.crilayla(pack_literals_then_copy(plain)) == plain
    with pytest.raises(cri.CriError):
        cri.crilayla(b"CRILAYLA" + struct.pack("<II", 99, 0) + bytes(0x100))


def made_up_cpk() -> bytes:
    packed = pack_literals_then_copy(bytes(range(256)) + b"abcdefgh" * 6)
    toc = utf([("DirName", 0x5A, None), ("FileName", 0x5A, None), ("FileSize", 0x54, None),
               ("ExtractSize", 0x54, None), ("FileOffset", 0x56, None)],
              [["", "plain.txt", 5, 5, 0x800], ["dir", "packed.bin", len(packed), 304, 0x800 + 0x10]], "CpkTocInfo")
    header = utf([("TocOffset", 0x56, None), ("ContentOffset", 0x56, None)], [[0x800, 0x1000]], "CpkHeader")
    data = bytearray(0x1800)
    data[0:4] = b"CPK "
    data[0x10:0x10 + len(header)] = header
    data[0x800:0x804] = b"TOC "
    data[0x810:0x810 + len(toc)] = toc
    data[0x1000:0x1005] = b"hello"
    data[0x1010:0x1010 + len(packed)] = packed
    return bytes(data)


def test_a_cpks_files(tmp_path, capsys):
    cpk = made_up_cpk()
    files = cri.cpk_files(cpk)
    assert [(f.path, f.offset) for f in files] == [("plain.txt", 0x1000), ("dir/packed.bin", 0x1010)]
    assert cri.cpk_read(cpk, files[0]) == b"hello"
    assert cri.cpk_read(cpk, files[1]) == bytes(range(256)) + b"abcdefgh" * 6
    (tmp_path / "a.cpk").write_bytes(cpk)
    assert cli.main(["cpk", str(tmp_path / "a.cpk"), "--extract", str(tmp_path / "out")]) == 0
    assert [json.loads(r)["path"] for r in capsys.readouterr().out.splitlines()] == ["plain.txt", "dir/packed.bin"]
    assert (tmp_path / "out" / "dir" / "packed.bin").read_bytes()[:3] == bytes([0, 1, 2])
