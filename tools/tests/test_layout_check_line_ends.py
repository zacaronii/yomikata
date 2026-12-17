"""layout-check on a window whose ground is two near shades, framed in white over a scene with white rain, its lines
running to its edges, with dense characters in boxes that hold just their ink: the shades count as one ground, and a
pixel row's ground is taken across the box's line of text, not past the window's edge into the scene, so every box
lines up, those at a line's ends too. Invented glyph pictures, no game."""

import hashlib
import random

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge  # noqa: E402

WHITE, SHADOW = (248, 248, 248), (16, 16, 24)
SCENE = [(30 + 7 * k, 90 + 3 * k, 40 + 5 * k) for k in range(20)]       # greens: the scene round the window


def glyph(char):
    """An invented 10 x 12 picture for a character, dense as a kanji's: about a third of it ink, from a hash."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[1 if (bits[(y * 7 + x) % 32] >> (x % 8)) & 3 == 3 or (bits[(y * 5 + x + 9) % 32] >> (x % 8)) & 7 == 7
             else 0 for x in range(10)] for y in range(12)]


def frames(tmp_path, pages):
    """A frame for each page: a scene with white rain, a window from x 20 to 140 in a white frame, its ground two
    near blues by turns a row at a time, and the page's lines from its left edge to its right, each character's ink
    white with a dark shadow below it, in 10 x 12 boxes."""
    screens = []
    for n, lines in enumerate(pages):
        rng = random.Random(n)
        image = PIL.new("RGB", (240, 160))
        for y in range(160):
            for x in range(240):
                image.putpixel((x, y), SCENE[rng.randrange(len(SCENE))])
        for k in range(60):                                                   # rain: white streaks
            x, y = rng.randrange(240), rng.randrange(150)
            for j in range(6):
                if 0 <= x + j < 240 and y + j < 160:
                    image.putpixel((x + j, y + j), WHITE)
        for y in range(97, 153):                                              # the window's white frame
            for x in range(17, 143):
                image.putpixel((x, y), WHITE)
        for y in range(100, 150):                                             # its ground, two shades by row
            for x in range(20, 140):
                image.putpixel((x, y), (0, 88 + 8 * (y % 2), 112 + 16 * (y % 2)))
        boxes = []
        for row, chars in enumerate(lines):
            for c, char in enumerate(chars):
                x0, y0 = 20 + 10 * c, 104 + 15 * row
                for y, line in enumerate(glyph(char)):
                    for x, ink in enumerate(line):
                        if ink:
                            image.putpixel((x0 + x, y0 + y), WHITE)
                            if y + 1 < 12 and not glyph(char)[y + 1][x]:
                                image.putpixel((x0 + x, y0 + y + 1), SHADOW)
                boxes.append(Box(char, (x0, y0, 10, 12), False))
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (20, 104, 120, 27), (240, 160), boxes, (240, 160)))
    return screens


PAGES = [("abcdefghijkl", "lkjihgfedcba"), ("ghijklabcdef", "fedcbalkjihg"), ("efghijklabcd", "dcbalkjihgfe")]


def test_dense_characters_at_a_lines_ends_line_up_on_a_shaded_window(tmp_path):
    screens = frames(tmp_path, PAGES)
    judge(screens)
    ends = [b for s in screens for b in s.boxes if b.rect[0] in (20, 130)]
    assert ends and {b.verdict for b in ends} == {"lines up"}
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
