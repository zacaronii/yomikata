"""layout-check's judge on made-up frames: a frame drawn a pixel off from the others (a screen that shakes) is found a
pixel off while the others line up, and text drawn over a picture rather than a window is told from it by its
colour. Invented glyph pictures, no game."""

import hashlib
import random

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge, text_colour  # noqa: E402

WHITE = (248, 248, 248)


def glyph(char):
    """An invented 8 x 12 picture for a character, its ink from a hash."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[(bits[(y * 5 + x) % 32] >> (x % 8)) & 1 for x in range(8)] for y in range(12)]


def frames(tmp_path, pages, shaken=(), ground=None):
    """A screen for each page (a row of characters at a row of its own), its boxes 12 x 16 from x 16; the frames
    in `shaken` drawn a pixel right. `ground` paints the frame (a picture) where None leaves it black."""
    screens = []
    for n, (row, chars) in enumerate(pages):
        image = PIL.new("RGB", (256, 224), (0, 0, 0))
        if ground:
            ground(image)
        y0, boxes = 16 + 24 * row, []
        for c, char in enumerate(chars):
            x0 = 16 + 12 * c
            for y, line in enumerate(glyph(char)):
                for x, ink in enumerate(line):
                    if ink:
                        image.putpixel((x0 + 2 + x + (n in shaken), y0 + 2 + y), WHITE)
            boxes.append(Box(char, (x0, y0, 12, 16), False))
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (8, y0 - 4, 240, 24), (256, 224), boxes, (256, 224)))
    return screens


PAGES = [(0, "abc"), (1, "bca"), (2, "cab"), (3, "abc"), (4, "bca")]


def test_a_shaken_frame_is_a_pixel_off_and_the_rest_line_up(tmp_path):
    screens = frames(tmp_path, PAGES, shaken={2})
    judge(screens)
    for n, screen in enumerate(screens):
        assert {b.verdict for b in screen.boxes} == ({"1 px off"} if n == 2 else {"lines up"})
    assert screens[2].verdict() == "3 a pixel off"


def test_as_many_shaken_frames_as_steady_are_unsure(tmp_path):
    screens = frames(tmp_path, PAGES[:4], shaken={2, 3})
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"unsure"}


def scenery(image):
    """A picture of many dark colours, none of them the ground of a box or of a pixel row."""
    rng = random.Random(7)
    colours = [(rng.randrange(20, 140), rng.randrange(20, 140), rng.randrange(20, 140)) for _ in range(40)]
    for y in range(image.height):
        for x in range(image.width):
            image.putpixel((x, y), colours[rng.randrange(len(colours))])


def test_text_over_a_picture_is_told_by_its_colour(tmp_path):
    screens = frames(tmp_path, PAGES, ground=scenery)
    images = [PIL.open(s.frame).convert("RGB") for s in screens]
    assert text_colour([(im, [b.rect for b in s.boxes], s.space) for im, s in zip(images, screens)]) == WHITE
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}


def test_a_window_has_no_text_colour(tmp_path):
    screens = frames(tmp_path, PAGES)
    images = [PIL.open(s.frame).convert("RGB") for s in screens]
    assert text_colour([(im, [b.rect for b in s.boxes], s.space) for im, s in zip(images, screens)]) is None
