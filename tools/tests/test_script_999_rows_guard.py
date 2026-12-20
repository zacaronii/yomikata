"""999's rows above the pen: where the rows the font's advances give would begin above the window's first row, the
guess is wrong, and the piece gets no layout rather than boxes in the wrong places. Invented text and font."""

from test_script_999_layout import NARRATION, memory, run
from test_script_999_rows import with_font


def test_rows_that_would_begin_above_the_window_give_no_layout():
    seg = ("あ" * 40).encode("cp932") + b"\x81\xa5"
    m = lambda shown, pen=None: with_font(memory(NARRATION, seg, shown, pen, [12, 24, 36, 48]))
    texts, lays = run([m(0), m(1)] + [m(1, (48, 15))] * 3)      # two rows above by the font, one by the pen
    assert len(texts) == 1
    assert lays == []
