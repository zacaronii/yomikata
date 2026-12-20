"""Dragon Quest IX's layout (games/nds/YDQJ.lua): a blank inside a row moves on 9 dots, a row's indent a whole cell.
Invented text."""

from test_script_dq9_layout import memory, run


def test_a_blank_after_ink_takes_nine_dots_and_an_indent_a_cell():
    page = "「そら　うみ\\n　くも　　かぜ<ADD>"
    texts, lays = run([memory("")] * 3 + [memory(page)] * 80)
    assert len(texts) == 1
    (lay,) = lays
    first = [[3, 314, 12, 20], [15, 314, 12, 20], [27, 314, 12, 20], None, [48, 314, 12, 20], [60, 314, 12, 20]]
    second = [None, [15, 334, 12, 20], [27, 334, 12, 20], None, None, [57, 334, 12, 20], [69, 334, 12, 20]]
    assert lay["glyphs"] == first + [None] + second
    assert lay["box"] == [3, 314, 78, 40]
