"""Fire Emblem: Rekka no Ken (games/gba/AGB-AE7J.lua): a window's page typed by a word among the game's processes
keeps its layout for as long as it waits for the button, not only for the frames its word counts after it last
moved (MOVED, 240); a word that has moved since wins over one held still; a layout closed after that time isn't
put back from the still word. Invented characters, font and pictures."""
import struct

from test_script_fe7_layout import A, I, ROW, THIRD, WAIT, Game, Run

PROCS = 0x02024E00
LONG = 600                                                 # ten seconds at 60 frames a second


class Words(Game):
    """The game with other words among the processes: {offset: value}, set over what Game puts there."""

    def __init__(self, *args, words=None, **kwargs):
        super().__init__(*args, **kwargs)
        self.words = words or {}

    def memory(self):
        read = super().memory()
        words = dict(self.words)

        def patched(address: int, size: int) -> bytes:
            data = bytearray(read(address, size))
            for offset, value in words.items():
                at = PROCS + offset - address
                if 0 <= at and at + 4 <= len(data):
                    data[at:at + 4] = struct.pack("<I", value)
            return bytes(data)
        return patched


def window(message=b"\0" + A + I + ROW + I + WAIT, words=None):
    game = Words(message, third=True, words=words)
    game.sprites = [(52, 40, 384, 5), (84, 40, 388, 5), (52, 56, 448, 5)]
    return game


def test_a_waiting_windows_page_keeps_its_layout_past_the_words_count():
    run = Run(window())
    run.tick(LONG)
    assert run.said() == ["あい\nい"]
    laid = run.layouts()
    assert len(laid) == 1 and laid[0] is not None


def test_each_frame_of_a_long_wait_has_the_layout():
    run = Run(window())
    run.tick(10)
    assert run.layouts() and run.layouts()[-1] is not None
    for _ in range(LONG):
        run.tick()
        assert run.layouts()[-1] is not None, f"closed at frame {run.frame}"


def test_a_word_that_has_moved_wins_over_one_held_still():
    message = b"\0" + A + I + WAIT + I + A + WAIT
    first_wait = THIRD + 1 + len(A + I)
    game = window(message, words={0x20: first_wait, 0x40: 0})
    run = Run(game)
    run.tick(300)
    assert run.said() == ["あい"] and run.layouts()[-1] is not None
    game.words = {0x20: first_wait}                        # Game's own word at 0x40, on the second page's wait
    run.tick(10)
    assert run.said() == ["あい", "いあ"]
    assert run.layouts()[-1] is not None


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


def test_a_waiting_bubbles_page_on_the_cpus_word_keeps_its_layout():
    """The story's talk in bubbles: the page's wait read from AT in the CPU's memory, held for ten seconds."""
    from test_script_fe7_layout import bubble
    run = Run(bubble())
    run.tick(10)
    assert run.said() == ["あい\nいあ"] and run.layouts()[-1] is not None
    for _ in range(LONG):
        run.tick()
        assert run.layouts()[-1] is not None, f"closed at frame {run.frame}"
    assert len(run.layouts()) == 1
