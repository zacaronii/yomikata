"""yomikata.ed6 on a made-up scena: its tables, triggers and functions. No game's bytes are here."""

import json
import struct

import pytest

from yomikata import cli, ed6


def made_up_scena() -> bytes:
    data = bytearray(0x400)
    data[0:10] = b"place\0\0\0\0\0"
    data[10:24] = b"X0001.x".ljust(14, b"\0")
    data[0x20:0x40] = b"\xff" * 0x20
    tables = [(0x80, 1), (0x84, 1), (0x88, 2), (0xC8, 0), (0xC8, 2), (0x108, 0)]
    for i, (at, count) in enumerate(tables):
        struct.pack_into("<2H", data, 0x42 + 4 * i, at, count)
    struct.pack_into("<3H", data, 0x5A, 0x3F0, 0x200, 0)
    struct.pack_into("<2H", data, 0x60, 0x300, 6)                      # three functions
    struct.pack_into("<3i", data, 0x88, 100, 0, -200)                  # two people
    struct.pack_into("<3i", data, 0xA8, -300, 0, 400)
    struct.pack_into("<8i", data, 0xC8, -1000, 0, -5000, 1000, 2000, -4000, 0, 2)   # a trigger running function 2
    struct.pack_into("<8i", data, 0xE8, 0, 0, 0, 10, 10, 10, 64, 1)                 # one switched off
    struct.pack_into("<3H", data, 0x300, 0x200, 0x220, 0x240)
    text = "あいう".encode("cp932") + b"\x01\x02" + b"abc!\0"
    data[0x240:0x240 + len(text)] = text
    return bytes(data)


def test_a_scenas_triggers_people_and_functions():
    scena = ed6.parse(made_up_scena())
    assert (scena.map_name, scena.file) == ("place", "X0001.x")
    assert scena.people == [(100, 0, -200), (-300, 0, 400)]
    assert [(t.middle, t.off, t.function) for t in scena.triggers] == [((0, 1000, -4500), False, 2), ((5, 5, 5), True, 1)]
    assert scena.functions == [0x200, 0x220, 0x240]
    assert scena.function(2) == scena.data[0x240:0x300]
    assert scena.strings(2) == ["あいう", "abc!"]
    with pytest.raises(ed6.Ed6Error):
        scena.function(3)


def test_not_a_scena_is_refused():
    with pytest.raises(ed6.Ed6Error):
        ed6.parse(b"\0" * 0x100)
    broken = bytearray(made_up_scena())
    struct.pack_into("<2H", broken, 0x52, 0x3F0, 9)                   # the triggers run past the end
    with pytest.raises(ed6.Ed6Error):
        ed6.parse(bytes(broken))


def test_the_command_reads_a_scena_out_of_a_snapshot(tmp_path, capsys):
    snap = tmp_path / "snap.ram"
    snap.write_bytes(b"\0" * 0x1000 + made_up_scena())
    assert cli.main(["ed6", str(snap), "--at", "0x08001000", "--function", "2"]) == 0
    rows = [json.loads(line) for line in capsys.readouterr().out.splitlines()]
    assert rows[0]["file"] == "X0001.x" and rows[1]["function"] == 2 and rows[-1]["strings"] == ["あいう", "abc!"]
