import json
import struct

import pytest

from yomikata import l5
from yomikata.cli import main


def stored(data: bytes) -> bytes:
    return struct.pack("<I", len(data) << 3) + data


def lz10_literals(data: bytes) -> bytes:
    """LZ10 with no back-references: a zero flag byte before each 8 bytes."""
    out = bytearray(struct.pack("<I", len(data) << 3 | 1))
    for i in range(0, len(data), 8):
        out += b"\0" + data[i: i + 8]
    return bytes(out)


def pad4(b: bytes) -> bytes:
    return b + bytes(-len(b) % 4)


def test_each_compression_method_unpacks():
    assert l5.decompress(stored(b"abc")) == b"abc"
    # LZ10: "ab", then three bytes back two (a b a): a flag byte 0b00100000, 2 literals, a reference (n-3=0, back-1=1)
    assert l5.decompress(struct.pack("<I", 5 << 3 | 1) + bytes([0x20]) + b"ab" + bytes([0x00, 0x01])) == b"ababa"
    # Huffman of 8 bits: a tree of two leaves, 'a' for 0 and 'b' for 1; "abba" is the bits 0110
    tree = bytes([1, 0xC0]) + b"ab"
    assert l5.decompress(struct.pack("<I", 4 << 3 | 3) + tree + struct.pack("<I", 0x60000000)) == b"abba"
    # Huffman of 4 bits: leaves 1 (bit 0) and 2 (bit 1); a byte is its low nibble first, so 0x21 is the bits 01
    assert l5.decompress(struct.pack("<I", 1 << 3 | 2) + bytes([1, 0xC0, 1, 2]) + struct.pack("<I", 0x40000000)) == b"\x21"
    # RLE: a run of 3 'x' (0x80), then 2 bytes as they are (0x01)
    assert l5.decompress(struct.pack("<I", 5 << 3 | 4) + bytes([0x80]) + b"x" + bytes([0x01]) + b"yz") == b"xxxyz"
    with pytest.raises(l5.L5Error):
        l5.decompress(struct.pack("<I", 4 << 3 | 6) + b"abcd")
    with pytest.raises(l5.L5Error):
        l5.decompress(struct.pack("<I", 9 << 3 | 1) + b"\0ab")


def made_up_archive(names_list=(b"a.bin", b"b.txt"), folder=b"dir/") -> bytes:
    """An XFSA archive of one directory and two files, its names packed with LZ10."""
    names = b"\0" + folder + b"\0"
    first_name = len(names)
    rel = []
    for n in names_list:
        rel.append(len(names) - first_name)
        names += n + b"\0"
    dirs = struct.pack("<IIII", 0, len(names_list) << 14 | 0, first_name, 1 << 16)
    datas = [b"one", b"tw"]
    files, data, at = b"", b"", 0
    for k, (n, d) in enumerate(zip(names_list, datas)):
        files += struct.pack("<III", 0, (at >> 4) | (rel[k] >> 9) << 26, len(d) | (rel[k] & 0x1FF) << 23)
        data += d + bytes(16 - len(d))
        at += 16
    tables = [pad4(stored(dirs)), pad4(stored(b"")), pad4(stored(files)), pad4(lz10_literals(names))]
    offsets, pos = [], 0x24
    for t in tables:
        offsets.append(pos)
        pos += len(t)
    data_at = (pos + 15) & ~15
    head = b"XFSA" + struct.pack("<5I", *offsets, data_at) + bytes(0x24 - 24)
    body = head + b"".join(tables)
    return body + bytes(data_at - len(body)) + data


def test_an_archives_files_are_listed_with_their_names_and_data():
    arc = made_up_archive()
    found = l5.xfsa(lambda at, n: arc[at: at + n])
    assert [(e.path, e.size) for e in found] == [("dir/a.bin", 3), ("dir/b.txt", 2)]
    assert [arc[e.offset: e.offset + e.size] for e in found] == [b"one", b"tw"]
    with pytest.raises(l5.L5Error):
        l5.xfsa(lambda at, n: (b"NOPE" + bytes(0x40))[at: at + n])


def made_up_script() -> bytes:
    strings = "f\0x\0".encode("shift_jis")
    functions = struct.pack("<IIHHHHHH", 0, 0, 0, 0, 1, 0, 0, 0)
    instructions = struct.pack("<HHHHI", 0, 2, 1000, 9200, 0)
    arguments = struct.pack("<IIII", 24, 2, 1, 0xFFFFFFFB)
    parts = [pad4(stored(functions)), pad4(stored(b"")), pad4(stored(instructions)), pad4(stored(arguments)), pad4(stored(strings))]
    at, offs = 0x20, []
    for p in parts:
        offs.append(at // 4)
        at += len(p)
    head = b"XSEQ" + struct.pack("<10H", 1, offs[0], offs[1], 0, offs[2], 1, offs[3], 2, 0, offs[4])
    return head + bytes(0x20 - len(head)) + b"".join(parts)


def test_a_script_is_listed_instruction_by_instruction():
    s = l5.xseq(made_up_script())
    assert [(f.name, f.first, f.count) for f in s.functions] == [("f", 0, 1)]
    assert s.listing() == ["f:", "      0  op9200   $1000   'x', -5"]
    assert s.listing(["g*"]) == []
    with pytest.raises(l5.L5Error):
        l5.xseq(b"XSCX" + bytes(0x20))


def test_the_command_lists_extracts_and_refuses_a_path_outside(tmp_path, capsys):
    arc = tmp_path / "x.fa"
    arc.write_bytes(made_up_archive())
    assert main(["l5", str(arc), "--only", "*.txt", "--extract", str(tmp_path / "out")]) == 0
    rows = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert [r["path"] for r in rows] == ["dir/b.txt"] and (tmp_path / "out/dir/b.txt").read_bytes() == b"tw"
    script = tmp_path / "s.xq"
    script.write_bytes(made_up_script())
    assert main(["l5", str(script)]) == 0 and "op9200" in capsys.readouterr().out
    bad = tmp_path / "bad.fa"
    bad.write_bytes(made_up_archive(folder=b"../"))
    assert main(["l5", str(bad), "--extract", str(tmp_path / "out2")]) == 1
    assert not (tmp_path / "a.bin").exists()


def made_up_arc0(folder=b"dir/") -> bytes:
    """An ARC0 archive of the root and one folder: a.bin at the root and b.txt and c.dat in the folder, its
    tables stored (method 0) and padded to four bytes."""
    names = b"\0" + b"a.bin\0" + folder + b"\0" + b"b.txt\0c.dat\0"
    folder_at = len(b"\0a.bin\0")
    folder_files = folder_at + len(folder) + 1
    dirs = struct.pack("<IHHHHII", 0, 1, 1, 0, 1, 1, 0)                         # the root: a.bin, named ""
    dirs += struct.pack("<IHHHHII", 0, 0, 0, 1, 2, folder_files, folder_at)    # the folder: b.txt, c.dat
    datas = [b"one", b"two", b"three"]
    files, at = b"", 0
    for name_at, data in zip((0, 0, len(b"b.txt\0")), datas):
        files += struct.pack("<IIII", 0, name_at, at, len(data))
        at += 16
    tables = [pad4(stored(dirs)), pad4(stored(b"")), pad4(stored(files)), pad4(stored(names))]
    offsets, pos = [], 0x48
    for t in tables:
        offsets.append(pos)
        pos += len(t)
    data_at = (pos + 15) & ~15
    head = b"ARC0" + struct.pack("<5I", *offsets, data_at) + struct.pack("<HHI", 2, 0, 3)
    body = head + bytes(0x48 - len(head)) + b"".join(tables)
    return body + bytes(data_at - len(body)) + b"".join(d + bytes(16 - len(d)) for d in datas)


def test_an_arc0_archive_is_listed_with_its_folders_names_and_data():
    arc = made_up_arc0()
    found = l5.arc0(lambda at, n: arc[at: at + n])
    assert [(e.path, e.size) for e in found] == [("a.bin", 3), ("dir/b.txt", 3), ("dir/c.dat", 5)]
    assert [arc[e.offset: e.offset + e.size] for e in found] == [b"one", b"two", b"three"]
    assert [e.path for e in l5.archive(lambda at, n: arc[at: at + n])] == ["a.bin", "dir/b.txt", "dir/c.dat"]
    with pytest.raises(l5.L5Error, match="ARC0"):
        l5.arc0(lambda at, n: made_up_archive()[at: at + n])
    with pytest.raises(l5.L5Error, match="XFSA or ARC0"):
        l5.archive(lambda at, n: (b"NOPE" + bytes(0x40))[at: at + n])


def test_the_command_lists_an_arc0_archive_and_refuses_a_path_outside(tmp_path, capsys):
    arc = tmp_path / "x.fa"
    arc.write_bytes(made_up_arc0())
    assert main(["l5", str(arc), "--only", "dir/*", "--extract", str(tmp_path / "out")]) == 0
    rows = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert [r["path"] for r in rows] == ["dir/b.txt", "dir/c.dat"] and (tmp_path / "out/dir/c.dat").read_bytes() == b"three"
    bad = tmp_path / "bad.fa"
    bad.write_bytes(made_up_arc0(folder=b"../"))
    assert main(["l5", str(bad), "--extract", str(tmp_path / "out2")]) == 1
