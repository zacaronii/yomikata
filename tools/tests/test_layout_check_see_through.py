"""layout-check on a window the scene shows through (no ground of its own), its text in white with a word picked
out in blue: both colours are found as the text's, its ink is those colours whatever is behind, and its boxes line
up. Invented glyph pictures, no game."""

import hashlib
import random

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge, text_colours  # noqa: E402

WHITE = (243, 243, 235)
BLUE = (105, 178, 243)


def glyph(char):
    """An invented 10 x 12 picture for a character: about a quarter of it ink, from a hash."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[(bits[(y * 7 + x) % 32] >> (x % 8)) & (bits[(y * 3 + x + 5) % 32] >> ((x + 3) % 8)) & 1
             for x in range(10)] for y in range(12)]


def scene(image, seed):
    """A scene of many dark colours, different in each frame, so no colour is half of any box."""
    rng = random.Random(seed)
    for y in range(image.height):
        for x in range(image.width):
            image.putpixel((x, y), (rng.randrange(0, 90), rng.randrange(0, 90), rng.randrange(0, 90)))


def frames(tmp_path, pages):
    """A frame for each page: a scene with the page's two lines over it, 16 apart, each character in a 12 x 12
    box; the first line in white, the second in blue."""
    screens = []
    for n, lines in enumerate(pages):
        image = PIL.new("RGB", (256, 224))
        scene(image, n)
        boxes = []
        for row, chars in enumerate(lines):
            for c, char in enumerate(chars):
                x0, y0 = 32 + 12 * c, 17 + 16 * row
                for y, line in enumerate(glyph(char)):
                    for x, ink in enumerate(line):
                        if ink:
                            image.putpixel((x0 + 1 + x, y0 + y), (WHITE, BLUE)[row])
                boxes.append(Box(char, (x0, y0, 12, 12), False))
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (0, 13, 256, 64), (256, 224), boxes, (256, 224)))
    return screens


PAGES = [("abcd", "dcba"), ("bcda", "abcd"), ("cdab", "bcda"), ("dabc", "cdab")]


def test_both_of_the_text_s_colours_are_found(tmp_path):
    screens = frames(tmp_path, PAGES)
    images = [PIL.open(s.frame).convert("RGB") for s in screens]
    found = text_colours([(im, [b.rect for b in s.boxes], s.space) for im, s in zip(images, screens)])
    assert set(found) == {WHITE, BLUE}


def test_text_over_a_scene_lines_up(tmp_path):
    screens = frames(tmp_path, PAGES)
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
