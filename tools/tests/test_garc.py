import json
import struct

import pytest

from yomikata import garc
from yomikata.cli import main


def lz11_literals(data: bytes) -> bytes:
    """An LZ11 stream with no copies: a zero flag byte before each 8 bytes."""
    out = bytearray(bytes([0x11]) + len(data).to_bytes(3, "little"))
    for i in range(0, len(data), 8):
        out += b"\0" + data[i: i + 8]
    return bytes(out + bytes(-len(out) % 4))


def made_up(files):
    """A GARC of `files`, each a list of (bit, bytes) sub-files."""
    data, table, fato_offsets = b"", b"", []
    for subs in files:
        fato_offsets.append(len(table))
        mask = sum(1 << bit for bit, _ in subs)
        table += struct.pack("<I", mask)
        for bit, blob in sorted(subs):
            start = len(data)
            data += blob + bytes(-len(blob) % 4)
            table += struct.pack("<III", start, start + len(blob), len(blob))
    fato = b"OTAF" + struct.pack("<IHH", 0xC + 4 * len(files), len(files), 0xFFFF) + struct.pack(f"<{len(files)}I", *fato_offsets)
    fatb = b"BTAF" + struct.pack("<II", 0xC + len(table), len(files)) + table
    fimb = b"BMIF" + struct.pack("<II", 0xC, len(data))
    data_at = 0x1C + len(fato) + len(fatb) + len(fimb)
    head = b"CRAG" + struct.pack("<IHHIII", 0x1C, 0xFEFF, 0x0400, 4, data_at, data_at + len(data)) + struct.pack("<I", 0)
    return head + fato + fatb + fimb + data


def test_files_and_their_sub_files_are_listed_and_unpacked():
    packed = lz11_literals(b"hello, zone")
    arc = made_up([[(0, b"plain")], [(0, packed)], [(0, b"en"), (1, b"ja")]])
    found = garc.entries(arc)
    assert [(e.name, e.size) for e in found] == [("0", 5), ("1", len(packed)), ("2", 2), ("2.1", 2)]
    assert [arc[e.offset: e.offset + e.size] for e in found][2:] == [b"en", b"ja"]
    assert garc.unpacked(arc[found[1].offset: found[1].offset + found[1].size]) == b"hello, zone"
    assert garc.unpacked(b"plain") == b"plain"
    with pytest.raises(garc.GarcError):
        garc.entries(b"NOPE" + bytes(0x40))


def test_the_command_lists_and_extracts_unpacked(tmp_path, capsys):
    arc = tmp_path / "x.garc"
    arc.write_bytes(made_up([[(0, b"plain")], [(0, lz11_literals(b"hello, zone"))]]))
    assert main(["garc", str(arc), "--extract", str(tmp_path / "out"), "--unpack"]) == 0
    rows = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert [(r["file"], r["lz11"]) for r in rows] == [("0", False), ("1", True)]
    assert (tmp_path / "out/1.bin").read_bytes() == b"hello, zone"
    assert main(["garc", str(arc), "--only", "0"]) == 0 and len(capsys.readouterr().out.splitlines()) == 1
    bad = tmp_path / "bad.garc"
    bad.write_bytes(b"CRAG" + bytes(0x30))
    assert main(["garc", str(bad)]) == 1


def made_up_zone(warps, people=1):
    """A ZO container: a header section, then entities with `people` and `warps` (to_zone, to_warp, z, h, x as the
    record keeps them)."""
    ent = bytearray(struct.pack("<I", 0) + bytes([0, people, len(warps), 0]))
    ent += bytes(0x30 * people)
    for to_zone, to_warp, z, h, x in warps:
        ent += struct.pack("<12H", 0, 0, to_zone, to_warp, 0, 0, z, h & 0xFFFF, x, 0, 0, 0)
    struct.pack_into("<I", ent, 0, len(ent))
    head = bytes(0x38)
    return b"ZO" + struct.pack("<H", 2) + struct.pack("<3I", 0x10, 0x10 + len(head), 0x10 + len(head) + len(ent)) + head + bytes(ent)


def test_a_zones_warps_are_read(tmp_path, capsys):
    zones = made_up([[(0, made_up_zone([]))], [(0, made_up_zone([(4, 1, 63, -9, 279)], people=0))]])
    found = [garc.zone_warps(e.index, zones[e.offset: e.offset + e.size]) for e in garc.entries(zones)]
    assert found[0] == [] and found[1] == [garc.Warp(1, 0, 4, 1, 279, -9, 63)]
    with pytest.raises(garc.GarcError):
        garc.zone_warps(0, b"XX" + bytes(16))
    arc = tmp_path / "zones.garc"
    arc.write_bytes(zones)
    assert main(["garc", str(arc), "--warps"]) == 0
    assert [json.loads(line) for line in capsys.readouterr().out.splitlines()] == [
        {"zone": 1, "warp": 0, "to_zone": 4, "to_warp": 1, "x": 279, "height": -9, "z": 63}]
