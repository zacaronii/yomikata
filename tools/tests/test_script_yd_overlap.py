"""Yuuyami Doori Tankentai (games/ps1/SLPS-02274.lua): a page whose cells include a longer page's leftover quads,
lying over this page's own glyphs, has no layout rather than boxes on top of other characters. Invented text."""

from test_script_yd_layout import Run, quad


def test_leftover_quads_over_this_pages_glyphs_give_no_layout():
    run = Run()
    # Cells 0 and 1 are this page's; cell 2's quad is a former page's, over cell 1's place.
    run.show("えおあ", [quad(0, 100, 194, 9), quad(1, 110, 194, 9), quad(2, 114, 194, 9)], frames=25)
    assert run.said() == ["えおあ"]
    assert run.layouts() == []


def test_cells_side_by_side_are_still_laid_out():
    run = Run()
    run.show("えおあ", [quad(0, 100, 194, 9), quad(1, 110, 194, 9), quad(2, 120, 194, 9)], frames=25)
    assert run.layouts()[-1]["glyphs"] == [[100, 194, 10, 16], [110, 194, 10, 16], [120, 194, 10, 16]]
