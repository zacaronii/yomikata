"""Megami Ibunroku Devil Survivor (games/nds/CVIJ.lua): when the next page of the same line types, or the window
fades, the last page's layout closes at once, not only when the next page has typed out. Invented text."""

from test_script_cvi_layout import memory, run

LINE = "そら<p>うみ"


def test_the_layout_closes_as_the_next_page_of_the_line_types():
    typed_out = [memory(LINE, 4)] + [memory(LINE)] * 10
    _, lays = run(typed_out + [memory(LINE, 7)] * 2)     # the next page has only begun to type
    assert lays[-1].get("closed")
    texts, lays = run(typed_out + [memory(LINE, 7)] * 5 + [memory(LINE)] * 10)
    assert [t["text"] for t in texts] == ["そら", "うみ"]
    assert [bool(e.get("closed")) for e in lays] == [False, True, False]


def test_the_layout_closes_while_the_window_fades():
    _, lays = run([memory(LINE, 4)] + [memory(LINE)] * 10 + [memory(LINE, 11)] * 3)
    assert lays[-1].get("closed")
