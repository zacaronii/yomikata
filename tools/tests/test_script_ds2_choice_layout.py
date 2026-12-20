"""Devil Survivor 2's layout (games/nds/TDVJ.lua): a page whose window object counts answers is a question in its
own box, though its kind word is 13 and its state typed; no talk window is drawn, so it gets no layout. Invented
text."""

import struct

from test_script_devil_survivor_2_layout import OBJ, memory, run


def with_answers(read, count):
    def both(address, size):
        if OBJ + 0xA0 <= address < OBJ + 0xA4:
            return struct.pack("<I", count)[address - OBJ - 0xA0:][:size]
        return read(address, size)
    return both


def test_a_page_with_answers_gets_no_layout():
    texts, lays = run([with_answers(memory("そら", 4), 2)] + [with_answers(memory("そら"), 2)] * 10)
    assert [t["text"] for t in texts] == ["そら"]
    assert lays == []


def test_the_same_page_without_answers_is_laid_out():
    texts, lays = run([with_answers(memory("そら", 4), 0)] + [with_answers(memory("そら"), 0)] * 10)
    assert [lay["glyphs"] for lay in lays] == [[[18, 336, 13, 14], [31, 336, 13, 14]]]
