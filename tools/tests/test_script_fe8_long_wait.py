"""Fire Emblem: Seima no Kouseki (games/gba/AGB-BE8J.lua): a window's page typed by a word among the game's
processes keeps its layout for as long as it waits for the button, not only for the frames its word counts after it
last moved (MOVED, 240); a layout closed after that time isn't put back from the still word. Invented characters,
font and pictures."""
from test_script_fe8_layout import Run, bubble

LONG = 600                                                 # ten seconds at 60 frames a second


def window():
    game = bubble()
    game.procs = True
    game.strips = {128: (10, 15), 188: (10, 17)}
    return game


def test_each_frame_of_a_long_wait_has_the_layout():
    run = Run(window())
    run.tick(10)
    assert run.said() == ["あい\nいあ"] and run.layouts()[-1] is not None
    for _ in range(LONG):
        run.tick()
        assert run.layouts()[-1] is not None, f"closed at frame {run.frame}"
    assert len(run.layouts()) == 1


def test_a_layout_closed_after_the_words_count_isnt_put_back():
    game = window()
    run = Run(game)
    run.tick(300)
    game.wiped = True
    run.tick(2)
    assert run.layouts()[-1] is None
    game.wiped = False
    run.tick(10)
    assert run.layouts()[-1] is None
