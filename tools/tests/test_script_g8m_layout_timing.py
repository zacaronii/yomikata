"""Paper Mario RPG (games/gc/G8MJ01.lua): a page's boxes come once its first character is drawn, not as the
bubble opens, and the next page's wait for its own; they go as the bubble closes (its slot's state 7 or 8).
Invented text."""

import os
import struct

import pytest

from yomikata import reader as rd

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import BUBBLE, BUBBLE_KEY, SLOTS_AT, of, pm_memory, pm_reader  # noqa: E402


def closing(read, state=7):
    def at(address, size):
        data = bytearray(read(address, size) or bytes(size))
        for k, byte in enumerate(struct.pack(">H", state)):
            if 0 <= SLOTS_AT + k - address < len(data):
                data[SLOTS_AT + k - address] = byte
        return bytes(data)
    return at


def test_no_boxes_until_the_pages_first_character_is_drawn():
    with pm_reader(pm_memory(BUBBLE, at=0)) as r:
        r.frame(1)
        events = r.take()
        assert len(of(events, "text")) == 1 and of(events, "layout") == []
        r.read = pm_memory(BUBBLE, at=3)
        r.frame(2)
        assert len(of(r.take(), "layout")) == 1


def test_the_next_pages_boxes_wait_for_its_first_character():
    # the new text takes the window, so the last page's boxes go with it; the new page's come once it is drawn
    with pm_reader(pm_memory(BUBBLE, at=3)) as r:
        r.frame(1)
        r.take()
        r.read = pm_memory(BUBBLE, at=20)     # the second page said, its first character not yet drawn
        r.frame(2)
        events = r.take()
        assert len(of(events, "text")) == 1 and of(events, "layout") == []
        r.read = pm_memory(BUBBLE, at=23)
        r.frame(3)
        assert [e.get("closed") for e in of(r.take(), "layout")] == [None]


def test_the_boxes_go_as_the_bubble_closes():
    with pm_reader(pm_memory(BUBBLE, at=3)) as r:
        r.frame(1)
        r.take()
        r.read = closing(pm_memory(BUBBLE, at=3))
        r.frame(2)
        assert [e.get("closed") for e in of(r.take(), "layout")] == [True]
