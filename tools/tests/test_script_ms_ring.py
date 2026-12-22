"""Moonlight Syndrome (games/ps1/SLPS-01001.lua): the list of sprites is a ring of 256. Once it has gone round,
what a page has just gained is the sprites before the next slot, across the ring's end, not the list's last ones.
Invented text."""

import struct

from test_script_ms_layout import Run, row


def ring_with(spots, start):
    """A ring full of an earlier page's sprites, with `spots` put in from slot `start` on, round its end."""
    slots = [struct.pack("<IIhhI", 0x03000000, 0x7C808080, 200, 100, 0)] * 256
    for i, (x, y) in enumerate(spots):
        slots[(start + i) % 256] = struct.pack("<IIhhI", 0x03000000, 0x7C808080, x, y, 0)
    return b"".join(slots), (start + len(spots)) % 256


def test_a_part_drawn_across_the_rings_end_gets_its_own_sprites():
    run = Run()
    ring, nxt = ring_with(row(176, 32, 45, 57, 71), 254)
    run.show("きょうは", [], ring=ring, nxt=nxt)
    assert run.said() == ["きょうは"]
    assert run.layouts()[-1]["glyphs"] == [[32, 176, 13, 16], [45, 176, 12, 16], [57, 176, 14, 16],
                                           [71, 176, 14, 16]]


def test_a_ring_gone_round_gives_the_sprites_before_the_next_slot():
    run = Run()
    ring, nxt = ring_with(row(160, 32, 46), 7)
    run.show("あめ", [], ring=ring, nxt=nxt)
    assert run.layouts()[-1]["glyphs"] == [[32, 160, 14, 16], [46, 160, 14, 16]]
