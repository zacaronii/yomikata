"""Dragon Quest V's layout (games/sfc/SFC-F061BF93.lua) where one frame's ink is more than a run a code: … drawn
with other characters in one frame (three dots, three runs), and the hero's name, drawn for one code (a run for
each of its characters: a layout the script keeps off until it is seen in play, turned on here). Invented glyph
pictures, characters and name."""

import os

import pytest

np = pytest.importorskip("numpy")

from yomikata import reader as rd  # noqa: E402
from yomikata.bundle import bundle  # noqa: E402

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_script_dq5_layout import (  # noqa: E402
    GLYPHS, SCRIPT, START, WAIT, Window, glyph, memory, video)

NAME = 0x2001
HERO = 0x1011
TABLE = "0100=甲\n0101=乙\n0366=…\n".encode()
CODES = {"甲": 0x100, "乙": 0x101, "…": 0x366}
DOTS = np.zeros((12, 10), dtype=bool)
DOTS[9:11, [0, 1, 4, 5, 8, 9]] = True                  # three dots, two columns apart
PICTURES = dict(GLYPHS, **{"…": DOTS, "あ": glyph(7, 8), "い": glyph(8, 6), "う": glyph(9, 8)})
PICTURES["う"][:, 3:5] = False                           # a character of two strokes, two columns apart
KANA = {"あ": 0x10, "い": 0x11, "う": 0x12}


def named(read, name):
    """`read` with the hero's name kept where the game keeps it: four codes of the menus' font."""
    codes = bytes([KANA[c] for c in name] + [0x01] * (4 - len(name)))

    def out(address, size):
        at = address - 0x7E0000 - NAME
        if 0 <= at < 4 and at + size <= 4:
            return codes[at:at + size]
        return read(address, size)
    return out


def run(frames, name="あい", hero_layout=True):
    """`frames`: (the queue, the window's picture) a frame each; with `hero_layout`, the script as a later change
    that turns on its hero's-name layout would have it."""
    source = bundle(SCRIPT)
    if hero_layout:
        assert "local HERO_LAYOUT = false" in source
        source = source.replace("local HERO_LAYOUT = false", "local HERO_LAYOUT = true")
    with rd.Reader(named(memory(*frames[0]), name), platform="sfc", game_id="SFC-F061BF93",
                   regions={"vram": video(frames[0][1])}, data={"tbl": TABLE}) as r:
        r.picture(256, 224)
        r.load(source, "SFC-F061BF93.lua")
        events = []
        for frame, (queue, pic) in enumerate(frames, 1):
            r.read = named(memory(queue, pic), name)
            r.regions["vram"] = video(pic)
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def begin(queue):
    """A message's first frames: the start mark leaves, then the game draws ＊ and 「."""
    window = Window()
    frames = [(queue[:], window.bytes())]
    queue.pop(0)
    frames.append((queue[:], window.bytes()))
    for c, at in (("＊", 0), ("「", 9)):
        window.draw(c, at, 0)
        frames.append((queue[:], window.bytes()))
    return window, frames


def draw(window, c, x):
    g = PICTURES[c]
    window.ink[0:12, x:x + g.shape[1]] |= g
    return x + g.shape[1] + 2


def test_dots_drawn_with_other_characters_in_one_frame_are_three_runs_each():
    queue = [START, CODES["甲"], CODES["…"], CODES["…"], CODES["乙"], WAIT, START, CODES["甲"], WAIT]
    window, frames = begin(queue)
    x = 16
    for c in "甲……乙":
        x = draw(window, c, x)
        queue.pop(0)
    frames.append((queue[:], window.bytes()))
    queue.pop(0)                                         # the wait leaves
    frames += [(queue[:], window.bytes())] * 40
    said, layouts = run(frames)
    assert [e["text"] for e in said] == ["「甲……乙"]
    assert layouts[0]["glyphs"] == [[33, 136, 7, 13], [40, 136, 9, 13], [49, 136, 12, 13], [61, 136, 12, 13],
                                    [73, 136, 7, 13]]


def hero_frames(name):
    """A message of the hero's name, then 乙: the name's code leaves once, and the game draws its characters a frame
    each."""
    queue = [START, HERO, CODES["乙"], WAIT, START, CODES["甲"], WAIT]
    window, frames = begin(queue)
    queue.pop(0)                                         # the name's code leaves
    x = 16
    for c in name:
        x = draw(window, c, x)
        frames.append((queue[:], window.bytes()))
    x = draw(window, "乙", x)
    queue.pop(0)
    frames.append((queue[:], window.bytes()))
    queue.pop(0)                                         # the wait leaves
    return frames + [(queue[:], window.bytes())] * 40


def test_the_heros_name_is_parted_into_its_characters_by_its_runs():
    said, layouts = run(hero_frames("あい"), name="あい")
    assert [e["text"] for e in said] == ["「あい乙"]
    assert layouts[0]["glyphs"] == [[33, 136, 7, 13], [40, 136, 10, 13], [50, 136, 8, 13], [58, 136, 7, 13]]


def test_a_message_with_the_heros_name_has_no_layout_until_that_is_turned_on():
    said, layouts = run(hero_frames("あい"), name="あい", hero_layout=False)
    assert [e["text"] for e in said] == ["「あい乙"] and layouts == []


def test_a_heros_name_whose_ink_doesnt_part_has_no_layout():
    said, layouts = run(hero_frames("うい"), name="うい")
    assert [e["text"] for e in said] == ["「うい乙"] and layouts == []


def test_the_last_character_leaving_with_its_wait_keeps_its_ink():
    queue = [START, CODES["甲"], CODES["乙"], WAIT, START, CODES["甲"], WAIT]
    window, frames = begin(queue)
    x = draw(window, "甲", 16)
    queue.pop(0)
    frames.append((queue[:], window.bytes()))
    draw(window, "乙", x)
    queue.pop(0)
    queue.pop(0)                                         # 乙 and the wait leave in the frame 乙 is drawn
    frames += [(queue[:], window.bytes())] * 41
    said, layouts = run(frames)
    assert [e["text"] for e in said] == ["「甲乙"]
    assert layouts[0]["glyphs"] == [[33, 136, 7, 13], [40, 136, 9, 13], [49, 136, 7, 13]]
