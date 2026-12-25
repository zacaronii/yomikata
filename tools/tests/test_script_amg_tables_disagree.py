"""Amagami (games/ps2/SLPS-25918.lua) on made-up memory and lines: when the draw tables disagree, there is no layout,
even when the table read last would fit the page on its own (the older test's cases had no layout either way)."""
from test_script_amg_layout import OPEN, Run, grid, values


def test_fewer_in_an_earlier_table():
    page = "あいう"
    cells, _ = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), cells[:2], other=cells)
    assert run.said() == [page] and run.layouts() == []


def test_as_many_elsewhere_in_an_earlier_table():
    page = "あいう"
    cells, _ = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), [(x + 5, y) for x, y in cells], other=cells)
    assert run.said() == [page] and run.layouts() == []


def test_the_last_table_alone_is_laid_out():
    page = "あいう"
    cells, _ = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), cells, other=cells)
    assert run.said() == [page] and len(run.layouts()) == 1
