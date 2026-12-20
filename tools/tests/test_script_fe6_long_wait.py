"""Fire Emblem: Fuuin no Tsurugi (games/gba/AGB-AFEJ.lua): a page reads its wait from the word in the CPU's memory
alone, so it keeps its layout for as long as it waits for the button. Invented characters, font and pictures."""
from test_script_fe6_layout import Run, bubble

LONG = 600                                                 # ten seconds at 60 frames a second


def test_each_frame_of_a_long_wait_has_the_layout():
    run = Run(bubble())
    run.tick(10)
    assert run.said() == ["あい\nいあ"] and run.layouts()[-1] is not None
    for _ in range(LONG):
        run.tick()
        assert run.layouts()[-1] is not None, f"closed at frame {run.frame}"
    assert len(run.layouts()) == 1
