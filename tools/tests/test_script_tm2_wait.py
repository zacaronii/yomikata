"""Tengai Makyou II: a page is laid out while it waits for the button, frame by frame as the game plays it.

In play the window's AT stands on the page's 0x12 for a few frames once it has typed out, then just past it for as
long as the page waits for the button; the press moves AT further on and the window goes. The message is invented.
"""
from test_script_tm2_layout import MESSAGE, PAGE, ROWS, Game, Run, boxes


def at(game: Game, offset: int):
    """AT `offset` bytes from where it stands on the page's 0x12."""
    body = b"\x0D".join(r.encode("shift_jis") for r in ROWS)
    game.ram[0x0095:0x0097] = (0xE000 + MESSAGE + len(body) + offset).to_bytes(2, "little")


def test_a_page_waiting_just_past_its_wait_keeps_its_layout_until_the_press():
    game = Game()
    game.window(rows=ROWS)
    game.message(ROWS)
    run = Run(game)
    run.tick(4)                                         # AT on the 0x12 a few frames
    at(game, 1)
    run.tick(25)                                        # then just past it while the page waits
    assert run.said() == [PAGE]
    lays = run.layouts()
    assert lays and lays[0]["glyphs"] == boxes(0, 168)
    assert None not in lays                             # the layout stays while the page waits
    at(game, 2)                                         # the press moves AT on
    run.tick(1)
    game.clear()                                        # and the window goes
    run.tick(3)
    assert run.said() == [PAGE] and run.layouts()[-1] is None


def test_a_page_moving_just_past_its_wait_at_once_is_still_laid_out():
    game = Game()
    game.window(rows=ROWS)
    game.message(ROWS)
    at(game, 1)
    run = Run(game)
    run.tick(10)
    assert run.said() == [PAGE]
    assert run.layouts()[0]["glyphs"] == boxes(0, 168)
