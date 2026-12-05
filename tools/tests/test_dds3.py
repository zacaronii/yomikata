"""yomikata.dds3 on made-up data: the packing's six kinds of token, a pack's entries and a DDT's tree."""

import json
import struct

import pytest

from yomikata import cli, dds3

# Every kind once: 3 bytes as they are, 2 zeros, a byte 4 times, a copy of 3 from 2 back, a copy of 4 from 7 back
# (16-bit), 2 bytes each followed by a zero, and a run of 40 zeros with its count in the next two bytes.
TOKENS = bytes([0x03]) + b"abc" + bytes([0x22]) + bytes([0x44, 0x7A]) + bytes([0x63, 0x02]) \
    + bytes([0x84, 0x07, 0x00]) + bytes([0xA2]) + b"xy" + bytes([0x20, 40, 0])
PLAIN = b"abc" + b"\0\0" + b"zzzz" + b"zzz" + b"zzzz" + b"x\0y\0" + bytes(40)


def test_each_kind_of_token():
    assert dds3.unpack(TOKENS, len(PLAIN)) == PLAIN


def test_broken_data_is_refused():
    with pytest.raises(dds3.Dds3Error):
        dds3.unpack(TOKENS[:-2], len(PLAIN))                 # ends early
    with pytest.raises(dds3.Dds3Error):
        dds3.unpack(bytes([0x63, 0x09]), 3)                  # a copy from before the start
    with pytest.raises(dds3.Dds3Error):
        dds3.unpack(bytes([0xC1, 0x00]), 1)                  # an unknown kind


def made_up_pack() -> bytes:
    pack = bytearray()
    for tag, body, packed, size in ((b"F2", TOKENS, 1, len(PLAIN)), (b"INF", b"plain!", 0, 6)):
        pack += struct.pack("<BBHI4sI", 1, packed, 0, 16 + len(body), tag.ljust(4, b"\0"), size) + body
        pack += bytes(-len(pack) % 64)
    pack += struct.pack("<BBHI4sI", 255, 0, 0, 16, b"END0", 0)
    return bytes(pack)


def test_a_packs_entries_and_their_data(tmp_path, capsys):
    pack = made_up_pack()
    found = dds3.entries(pack)
    assert [(e.tag, e.packed, e.offset) for e in found] == [("F2", True, 0), ("INF", False, 64)]
    assert found[0].data(pack) == PLAIN and found[1].data(pack) == b"plain!"
    with pytest.raises(dds3.Dds3Error):
        dds3.entries(pack[:-16])                             # no END0
    (tmp_path / "x.LB").write_bytes(pack)
    assert cli.main(["dds3", str(tmp_path / "x.LB"), "--extract", str(tmp_path / "out")]) == 0
    assert [json.loads(r)["tag"] for r in capsys.readouterr().out.splitlines()] == ["F2", "INF"]
    assert (tmp_path / "out" / "0.F2").read_bytes() == PLAIN


def test_a_ddts_tree():
    names = b"\0top\0a.bin\0b.bin\0"
    # root (unnamed) -> "top" (folder of 2) -> a.bin, b.bin; the names follow the records
    base = 48
    ddt = struct.pack("<IIi", base + 0, 12, -1) + struct.pack("<IIi", base + 1, 24, -2) \
        + struct.pack("<IIi", base + 5, 100, 7) + struct.pack("<IIi", base + 11, 200, 9) + names
    assert dds3.tree(ddt) == [("top/a.bin", 100, 7), ("top/b.bin", 200, 9)]
