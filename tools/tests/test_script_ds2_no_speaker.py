"""Devil Survivor 2 (games/nds/TDVJ.lua): a page with no speaker (its name's pointer not in memory) is a narration
or help window drawn in a box of its own, so it is said but gets no layout on the talk window's grid. Invented
text."""

import struct

from test_script_devil_survivor_2_layout import OBJ, memory, run


def no_speaker(read):
    def both(address, size):
        if OBJ + 0xA8 <= address < OBJ + 0xAC:
            return bytes(4)[address - OBJ - 0xA8:][:size]
        return read(address, size)
    return both


def test_a_page_with_no_speaker_is_said_but_not_laid_out():
    texts, lays = run([no_speaker(memory("そら", 4))] + [no_speaker(memory("そら"))] * 10)
    assert [t["text"] for t in texts] == ["そら"] and lays == []


def test_the_same_page_with_a_speaker_is_laid_out():
    texts, lays = run([memory("そら", 4)] + [memory("そら")] * 10)
    assert [lay["glyphs"] for lay in lays] == [[[18, 336, 13, 14], [31, 336, 13, 14]]]
