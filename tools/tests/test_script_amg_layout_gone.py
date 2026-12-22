"""Amagami's layout goes when the window stops drawing its page while the page's list stands (a scene's end fades
the window out before the list is emptied). Invented text."""

from test_script_amg_layout import OPEN, Run, grid, values


def test_the_layout_goes_two_frames_after_the_pages_characters_stop_being_drawn():
    page = "あいう"
    cells, _ = grid([page])
    run = Run()
    run.show(OPEN + [2] + values(page), cells)
    assert len(run.layouts()) == 1
    run.show(OPEN + [2] + values(page), cells)         # still drawn: stays
    run.show(OPEN + [2] + values(page), None)          # one frame without: stays
    assert run.layouts()[-1] is not None
    run.show(OPEN + [2] + values(page), cells)         # back: the count starts again
    run.show(OPEN + [2] + values(page), None)
    assert run.layouts()[-1] is not None
    run.show(OPEN + [2] + values(page), None)          # two frames running: gone
    assert run.layouts()[-1] is None
    assert run.said() == [page]
