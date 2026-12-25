"""Memories Off 2nd (games/ps1/SLPS-03292.lua) on made-up memory and lines: no boxes while the window draws no text
(its +4 byte 2), however long that lasts; the older test held it for a single frame, under the settle count."""
from test_script_mo2_layout import SETTLE, Run, memory


def test_no_boxes_while_the_window_draws_no_text_however_long():
    run = Run()
    run.show(memory(["あいう"], drawn=2), frames=SETTLE + 3)
    assert run.layouts() == []
    run.show(memory(["あいう"]), frames=SETTLE + 1)
    assert len(run.layouts()) == 1
