"""Memories Off 2nd (games/ps1/SLPS-03292.lua): no boxes while the player has hidden the window (the byte 0x1144
after the windows' base, the window record unchanged), and none until a page has stood drawn a few frames, as
the picture trails memory. Invented text."""

from test_script_mo2_layout import BASE, SETTLE, Run, cells, memory

HIDDEN = BASE + 0x1144


def hidden(read):
    return lambda address, size: (b"\x01" + read(address + 1, size - 1)[:size - 1]
                                  if address == HIDDEN else read(address, size))


def test_hiding_the_window_closes_the_layout_and_showing_it_brings_it_back():
    run = Run()
    page = memory(["あいう"])
    run.show(page, frames=SETTLE)
    run.show(hidden(page), frames=3)
    assert run.layouts() == [cells(["あいう"]), None]
    run.show(page, frames=SETTLE)
    assert run.layouts()[-1] == cells(["あいう"])


def test_no_boxes_until_the_page_has_stood_drawn():
    run = Run()
    run.show(memory(["あいう"]), frames=SETTLE - 1)
    assert run.layouts() == []
    run.show(memory(["あいう"]))
    assert run.layouts() == [cells(["あいう"])]
