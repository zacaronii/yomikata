"""Dunamis 15 (games/psp/ULJM06119.lua) on made-up memory and lines: the name window is looked for again when a line
is said, so one made after the line window was found still gives the speaker."""
from test_script_dunamis15 import Memory, run, ONE, TWO


def scene(line, name=None, with_name_window=True, string_at=0x08A20000):
    m = Memory()
    m.widget(0x08A10000, (460, 80), string_at)
    m.string(string_at, line)
    if with_name_window:
        m.widget(0x08A10400, (115, 26), 0x08A20400 if name else None)
        if name:
            m.string(0x08A20400, name)
    return m.snapshot()


def test_name_window_there_from_the_start():
    assert run([scene(ONE), scene(TWO, "なまえ", string_at=0x08A20200)]) == [(ONE, None), (TWO, "なまえ")]


def test_name_window_made_after_the_line_window_was_found():
    later = scene(TWO, "なまえ", string_at=0x08A20200)
    assert run([scene(ONE, with_name_window=False), later] + [later] * 50) == [(ONE, None), (TWO, "なまえ")]


def test_name_window_gone_for_a_moment_then_back():
    said = run([scene(ONE, "なまえ"), scene(ONE, with_name_window=False), scene(TWO, "べつ", string_at=0x08A20200)])
    assert said == [(ONE, "なまえ"), (TWO, "べつ")]
