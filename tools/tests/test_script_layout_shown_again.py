"""Seiken Densetsu 3 and Final Fantasy V: a page shown again (its window shut and opened on it, or the page drawn anew) gets its boxes back, though it
isn't said again. Invented lines, as in each game's own layout tests."""

from test_script_seiken3_layout import banded, cells, page
from test_script_seiken3_layout import run as run_seiken3


def test_seiken3_page_shown_again():
    shown = banded(page([[1, 2]]), 38, 24, 0x59)
    shut = banded(page([[1, 2]], open_=False), 38, 24, 0x59)
    loading = banded(page([[1, 2]], idle=False), 38, 24, 0x59)
    for between in (shut, loading):
        said, layouts = run_seiken3([shown] * 40 + [between] * 5 + [shown] * 40)
        assert said == ["そら"]
        assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
        assert layouts[-1]["glyphs"] == cells([2], 43)


def test_ff5_page_shown_again():
    from test_script_ff5_layout import box, moment
    from test_script_ff5_layout import run as run_ff5
    shown, shut = moment([[0x40, 0x41]]), moment([[0x40, 0x41]], open_=False)
    said, layouts = run_ff5([shown] * 10 + [shut] * 3 + [shown] * 10)
    assert said == ["そら"]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[-1]["glyphs"] == [box(0, 0), box(0, 1)]
