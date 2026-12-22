"""Tokimeki Memorial 4 (games/psp/NPJH50127.lua): when the window goes while its page still reads typed (the log
screen), the layout closes once neither display list draws its run; one list still drawing it keeps it.
Invented text."""

from test_script_tm4_layout import Run, cells


def test_the_layout_closes_when_neither_list_draws_the_page_any_more():
    run = Run()
    drawn, _ = cells(["だれか「あいう」"])
    run.show(page="あいう", lists=drawn)
    run.show(page="あいう", lists=None, frames=3)
    assert run.said() == ["だれか「あいう」"]
    assert [lay is None for lay in run.layouts()] == [False, True]


def test_one_list_still_drawing_it_keeps_the_layout():
    run = Run()
    drawn, _ = cells(["だれか「あいう」"])
    run.show(page="あいう", lists=drawn)
    run.show(page="あいう", lists=(drawn, None), frames=3)
    assert [lay is None for lay in run.layouts()] == [False]
