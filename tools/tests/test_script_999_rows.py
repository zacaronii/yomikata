"""999's rows above the pen (games/nds/BSKJ.lua): the game's table holds only the pen's row, so the characters of a
piece on the rows above are placed one after another by the advances the game's font gives (found through the
font's own index, at run time), from where the piece began. Invented text and an invented font."""

import struct

from test_script_999_layout import NARRATION, WAIT, memory, run

FONT, HEAD, INDEX, GLYPHS = 0x021304A4, 0x02265000, 0x02266000, 0x02267000
ADVANCES = {"あ": 12, "い": 11, "う": 12, "え": 10, "お": 9}


def font():
    """The font as the game keeps it: a word pointing at "SIRO", whose second word points at the index (how many,
    where the characters begin, then an offset in twos of bytes for each, in the order of their codes)."""
    codes = sorted((int.from_bytes(c.encode("cp932"), "big"), a) for c, a in ADVANCES.items())
    glyphs = b"".join(struct.pack("<HBBBBBB", code, 0, 10, 0, 0, a, 14) for code, a in codes)   # no rows drawn
    index = struct.pack("<IIII", len(codes), 1, 2, GLYPHS) + struct.pack(f"<{len(codes)}H", *(4 * i for i in
                                                                                               range(len(codes))))
    return {FONT: struct.pack("<I", HEAD), HEAD: b"SIRO" + struct.pack("<I", INDEX), INDEX: index, GLYPHS: glyphs}


def with_font(read):
    chunks = font()

    def both(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return read(address, size)
    return both


def test_a_piece_drawn_whole_at_once_takes_the_row_above_from_the_font():
    seg = "あいう".encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None, row=(): with_font(memory(NARRATION, seg, shown, pen, row))
    texts, lays = run([m(0), m(1), m(1, (12, 15), [12]), m(1, (12, 15), [12]), m(1, (12, 15), [12])])
    assert [t["text"] for t in texts] == ["あいう"]
    (lay,) = lays
    assert lay["glyphs"] == [[8, 200, 12, 15], [20, 200, 11, 15], [8, 215, 12, 15]]


def test_a_later_piece_goes_on_from_where_the_last_stopped():
    seg = "あい".encode("cp932") + WAIT + "うえお".encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None, row=(): with_font(memory(NARRATION, seg, shown, pen, row))
    one = [m(1, (23, 0), [12, 23])] * 3
    two = [m(2, (23, 0), [12, 23])] + [m(2, (19, 15), [10, 19])] * 3          # the row breaks after う, as drawn
    texts, lays = run([m(0), m(1)] + one + two)
    assert [t["text"] for t in texts] == ["あい", "うえお"]
    assert [lay.get("glyphs") for lay in lays if lay.get("glyphs")][-1] == [[31, 200, 12, 15], [8, 215, 10, 15],
                                                                           [18, 215, 9, 15]]


def test_rows_above_break_where_the_next_character_would_pass_the_end():
    seg = ("あ" * 40).encode("cp932") + b"\x81\xa5"
    row = [12, 24, 36, 48]
    m = lambda shown, pen=None: with_font(memory(NARRATION, seg, shown, pen, row))
    texts, lays = run([m(0), m(1)] + [m(1, (48, 30))] * 3)
    (lay,) = lays
    tops = [g[1] for g in lay["glyphs"]]
    assert tops == [200] * 18 + [215] * 18 + [230] * 4                    # 18 of 12 dots fill a row's 216
    assert [g[0] for g in lay["glyphs"][18:21]] == [8, 20, 32]


def test_without_the_font_a_piece_on_one_row_is_still_laid_out():
    seg = "あい".encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None, row=(): memory(NARRATION, seg, shown, pen, row)
    texts, lays = run([m(0), m(1)] + [m(1, (23, 0), [12, 23])] * 3)
    (lay,) = lays
    assert lay["glyphs"] == [[8, 200, 12, 15], [20, 200, 11, 15]]
