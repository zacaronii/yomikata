"""Policenauts' layout (games/ps1/SLPS-00215.lua): a page's characters boxed where the pen walk puts them, only while
the window's sprite is drawn. Invented lines."""

import struct

from test_scripts import ROOT, pn_memory  # noqa: E402
from yomikata import reader as rd
from yomikata.bundle import bundle

SPRITE, PACKET = 0x800FC260, 0x8006A478
DATA = {"tbl": (ROOT / "tables/ps1/SLPS-00215.tbl").read_bytes()}


def sprite(hidden=False, rect=(78, 162, 216, 60)):
    """The window's sprite object: its flags, the text object it points at, its rectangle."""
    obj = bytearray(0x30)
    obj[0x0C:0x10] = struct.pack("<I", 0x40000000 if hidden else 0)
    obj[0x10:0x14] = struct.pack("<I", 0x80067D10)
    x, y, w, h = rect
    obj[0x22:0x2C] = struct.pack("<5h", x, 0, y, w, h)
    return bytes(obj)


def packet(linked=True):
    """The window's sprite packet among the frame's, and the next packet's tag (pointing back at it when linked)."""
    back = PACKET & 0xFFFFFF if linked else 0x06A000
    return struct.pack("<II2hI2hI", 0x0406CE24, 0x65000000, 78, 162, 0x33289000, 216, 60, 0x02000000 | back)


def memory(text, shown=True, hidden=False, linked=True, rect=(78, 162, 216, 60)):
    base = pn_memory(text)
    extra = {SPRITE: sprite(hidden, rect), PACKET: packet(linked)} if shown else {}

    def read(address, size):
        if not any(start < address + size and address < start + len(data) for start, data in extra.items()):
            return base(address, size)
        block = bytearray(base(address, size).ljust(size, b"\0"))     # a stretch read whole, the chunks in it
        for start, data in extra.items():
            for k, byte in enumerate(data):
                if 0 <= start + k - address < size:
                    block[start + k - address] = byte
        return bytes(block)
    return read


def run(moments):
    """Text and layout events for each moment (a memory) in turn."""
    out = []
    with rd.Reader(memory(None, shown=False), platform="ps1", game_id="SLPS-00215", data=DATA) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-00215.lua"), "SLPS-00215.lua")
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            events = r.take()
            out.append(([e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]))
    return out


def test_a_page_is_boxed_while_its_sprite_is_drawn():
    out = run([memory("あいう"), memory("あいう"), memory("あいう")])
    assert out[0] == (["あいう"], [])                                   # laid out from the next frame
    layout = out[1][1][-1]
    assert layout["space"] == [320, 240] and layout["box"] == [78, 169, 36, 12]
    assert layout["glyphs"] == [[78, 169, 12, 12], [90, 169, 12, 12], [102, 169, 12, 12]]
    assert out[2] == ([], [])


def test_a_reading_takes_no_box():
    out = run([memory("あれは#R{愛、アイ}#だ")] * 2)
    assert out[1][1][-1]["glyphs"] == [[78 + 12 * k, 169, 12, 12] for k in range(5)]


def test_no_layout_until_the_sprite_is_drawn_and_none_once_it_is_hidden():
    out = run([memory("あい", shown=False), memory("あい", linked=False), memory("あい"),
               memory("あい", hidden=True), memory("あい")])
    assert out[0] == (["あい"], []) and out[1] == ([], [])
    assert out[2][1] and not out[2][1][-1].get("closed")
    assert out[3][1] and out[3][1][-1].get("closed")                   # hidden: the packet may still be there
    assert out[4][1] and not out[4][1][-1].get("closed")               # drawn again


def test_pages_the_walk_does_not_know_get_no_layout():
    out = run([memory("あいAB"), memory("あいAB")])                     # ASCII is drawn narrower
    assert out[0][0] == ["あいＡＢ"] and out[0][1] == [] and out[1] == ([], [])
    out = run([memory("あい", rect=(78, 162, 200, 60))] * 2)            # another sprite, not the window's
    assert out == [(["あい"], []), ([], [])]
