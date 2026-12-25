"""Xenogears' script (games/ps1/SLPS-01160.lua) on made-up memory and lines: where the window's pointer stands on a
zero that is the second byte of a two-byte character (0xF8 to 0xFE before it), nothing is said and the script goes
on; it once compared that character with a number and stopped."""
import struct

from test_scripts import ROOT, bundle, rd, xenogears_memory

BASE, FIRST = 0x80110000, 12
TABLE = "# made up\n6C=そ\n6D=ら\nF800=空\n".encode()


def run(message, at, then=None):
    block = struct.pack("<IHH", 1, FIRST, 0) + bytes(4) + message
    walk = [xenogears_memory(block, at)] * 4
    if then:
        walk += [xenogears_memory(block, then)] * 4
    with rd.Reader(walk[0], platform="ps1", game_id="SLPS-01160", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-01160.lua"), "SLPS-01160.lua")
        said, logs = [], []
        for frame, read in enumerate(walk, 1):
            r.read = read
            r.frame(frame)
            for kind, e in r.take():
                (said if kind == "text" else logs).append(e["text"] if kind == "text" else e)
        return said, logs


def test_a_zero_inside_a_two_byte_character_is_no_end():
    message = bytes.fromhex("6c f8 00 6d 00")                              # そ空ら, the end
    said, logs = run(message, BASE + FIRST + 2, then=BASE + FIRST + 4)
    assert said == ["そ空ら"], logs
    assert not any("failed" in str(e) for e in logs), logs
