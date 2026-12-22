"""Pocket Monsters Black (games/nds/IRBJ.lua, lib/pokemon5.lua): when the printer's message is done and the window
shut (its word 4 before the pointer goes to 0), the layout closes, though the printer stays with the same pointer.
Invented text."""

from test_script_irb_layout import TEXT, memory, rd, ROOT, bundle
from test_scripts import white_message

MESSAGE = white_message(["あい", 0xF000, 0xBE01, 0, "う"])


def frames(reads):
    with rd.Reader(reads[0], platform="nds", game_id="IRBJ") as r:
        r.picture(256, 384)
        r.load(bundle(ROOT / "games/nds/IRBJ.lua"), "IRBJ.lua")
        events = []
        for frame, read in enumerate(reads, 1):
            r.read = read
            r.frame(frame)
            events += [(kind, e) for kind, e in r.take() if kind == "layout"]
    return [bool(e.get("closed")) for _, e in events]


def test_the_layout_closes_when_the_window_shuts_with_the_printer_still_there():
    up, shut = memory(MESSAGE, TEXT + 2 * 5), memory(MESSAGE, TEXT + 2 * 5, busy=0)
    assert frames([up] * 30 + [shut] * 5) == [False, True]


def test_the_layout_stays_while_the_window_is_up():
    assert frames([memory(MESSAGE, TEXT + 2 * 5)] * 40) == [False]
