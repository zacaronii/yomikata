"""layout-check on a window the scene shows through in flat bands (a dark ground and its shades half of every box,
a band far from them): the text's colours, found where the scene behind is busy, are its ink there too, and a
scene colour that falls in boxes a little more than out isn't taken for one. Invented glyph pictures, no game."""

import hashlib
import random

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge, text_colours  # noqa: E402

WHITE = (243, 243, 235)
BLUE = (105, 178, 243)
BROWN = (150, 90, 60)                                   # a little of the busy scene, among the glyphs
BAND = (73, 40, 28)                                     # a band far from the others
BANDS = [(20, 16, 20), (24, 16, 24), (36, 20, 24), (16, 16, 20)]


def glyph(char):
    """An invented 10 x 12 picture for a character: about a quarter of it ink, from a hash."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[(bits[(y * 7 + x) % 32] >> (x % 8)) & (bits[(y * 3 + x + 5) % 32] >> ((x + 3) % 8)) & 1
             for x in range(10)] for y in range(12)]


def busy(image, seed):
    """A scene of many dark colours, different in each frame."""
    rng = random.Random(seed)
    for y in range(image.height):
        for x in range(image.width):
            image.putpixel((x, y), (rng.randrange(0, 90), rng.randrange(0, 90), rng.randrange(0, 90)))


def banded(image, seed):
    """Flat rows of dark shades, and every seventh row far from them."""
    rng = random.Random(seed)
    for y in range(image.height):
        colour = BAND if y % 7 == 3 else rng.choice(BANDS)
        for x in range(image.width):
            image.putpixel((x, y), colour)


def frames(tmp_path, pages):
    """The first half of the pages over a busy scene (with a few brown pixels in each box), the rest over bands;
    two lines 18 apart, the first white and the second blue, each character in a 12 x 12 box."""
    screens = []
    for n, lines in enumerate(pages):
        image = PIL.new("RGB", (256, 224))
        over_busy = n < len(pages) // 2
        (busy if over_busy else banded)(image, n)
        boxes = []
        for row, chars in enumerate(lines):
            for c, char in enumerate(chars):
                x0, y0 = 32 + 12 * c, 17 + 18 * row
                if over_busy:
                    for k in range(3):
                        image.putpixel((x0 + 11, y0 + 4 * k), BROWN)
                for y, line in enumerate(glyph(char)):
                    for x, ink in enumerate(line):
                        if ink:
                            image.putpixel((x0 + 1 + x, y0 + y), (WHITE, BLUE)[row])
                boxes.append(Box(char, (x0, y0, 12, 12), False))
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (0, 13, 256, 64), (256, 224), boxes, (256, 224)))
    return screens


PAGES = [("abcd", "dcba"), ("bcda", "abcd"), ("cdab", "bcda"), ("dabc", "cdab"),
         ("abcd", "bcda"), ("cdab", "dabc"), ("bcda", "cdab"), ("dabc", "abcd")]


def test_a_scene_colour_a_little_commoner_in_boxes_is_not_the_text_s(tmp_path):
    screens = frames(tmp_path, PAGES)
    images = [PIL.open(s.frame).convert("RGB") for s in screens]
    found = text_colours([(im, [b.rect for b in s.boxes], s.space) for im, s in zip(images, screens)])
    assert set(found) == {WHITE, BLUE}


def test_text_over_flat_bands_lines_up(tmp_path):
    screens = frames(tmp_path, PAGES)
    judge(screens)
    assert {b.verdict for s in screens[4:] for b in s.boxes} == {"lines up"}
