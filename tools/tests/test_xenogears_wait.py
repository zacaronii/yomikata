"""Xenogears' script over a page inside a message while it waits for a button: the window's pointer stands just past
the page's end, with the flag of a wait up. Every line here is made up."""
import struct

import pytest
from test_scripts import ROOT, bundle, rd, xenogears_memory

BASE, FIRST, WINDOW = 0x80110000, 12, 0x800C1B84
TABLE = "# made up\n5C=「\n6C=そ\n6D=ら\n".encode()
MESSAGE = bytes.fromhex("6d 01 5c 6c 02 6d6d 00")                          # who speaks, 「そ, a wait, らら
BLOCK = struct.pack("<IHH", 1, FIRST, 0) + bytes(4) + MESSAGE
PAGE_END, END = BASE + FIRST + 4, BASE + FIRST + 7


def memory(at, waiting):
    """The field's window with its pointer at `at`, and the flag of a wait up or not."""
    under = xenogears_memory(BLOCK, at)

    def read(address, size):
        out = under(address, size)
        if waiting and out and address <= WINDOW + 0x10 < address + size:
            out = bytearray(out)
            out[WINDOW + 0x10 - address] |= 0x40
            out = bytes(out)
        return out
    return read


def said(walk):
    with rd.Reader(memory(0, False), platform="ps1", game_id="SLPS-01160", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-01160.lua"), "SLPS-01160.lua")
        out = []
        for frame, (at, waiting) in enumerate(walk, 1):
            r.read = memory(at, waiting)
            r.frame(frame)
            out += [(frame, e.get("speaker") or None, e["text"]) for e in r.take("text")]
        return out


@pytest.mark.parametrize("walk, wanted", [
    ([(PAGE_END + 1, True)] * 5, [(1, "ら", "「そ")]),                       # a state loaded on the wait: said, once
    ([(PAGE_END + 1, False)] * 5, []),                                      # past the page's end with no wait: typing on
    ([(PAGE_END, False)] + [(PAGE_END + 1, True)] * 3 + [(END, False)] * 2,  # in play: each page once
     [(1, "ら", "「そ"), (5, "ら", "らら")]),
])
def test_a_page_inside_a_message_is_said_while_it_waits(walk, wanted):
    assert said(walk) == wanted
