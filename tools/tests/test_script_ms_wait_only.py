"""Moonlight Syndrome (games/ps1/SLPS-01001.lua) says a page only when the window waits for a press (STATE 2), with
what it gained since it was last said: not at a pause inside the page (6) or a timed wait (3), however long it
stands there, where the rest of the page types on before the last characters have faded in. Invented text."""

from test_script_ms_layout import OLD, Run, row

PAUSE, TIMED = 6, 3


def test_a_page_standing_at_a_pause_is_not_said():
    run = Run()
    for _ in range(90):
        run.show("きょうは", OLD + row(160, 32, 45, 57, 71), state=PAUSE)
    assert run.said() == []


def test_a_page_at_a_timed_wait_is_not_said():
    run = Run()
    for _ in range(90):
        run.show("きょうは", OLD + row(160, 32, 45, 57, 71), state=TIMED)
    assert run.said() == []


def test_rows_typed_after_a_pause_are_said_with_it_at_the_wait():
    run = Run()
    first = OLD + row(160, 32, 45, 57, 71)
    for _ in range(60):
        run.show("きょうは", first, state=PAUSE)
    run.show("きょうは\nあめ", first + row(176, 32, 46))
    assert run.said() == ["きょうは\nあめ"]
