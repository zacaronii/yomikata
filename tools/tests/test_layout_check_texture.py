"""layout-check on a window whose ground is a texture of many colours (as a stone-faced window is) over a scene of
others: the text's colour is told from the texture by the ground between the window's lines, and its boxes line
up. Invented glyph pictures, no game."""

import hashlib
import random

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge, text_colour  # noqa: E402

WHITE = (248, 248, 248)


def glyph(char):
    """An invented 10 x 12 picture for a character, thin as a kana's: about an eighth of it ink, from a hash."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[(bits[(y * 7 + x) % 32] >> (x % 8)) & (bits[(y * 3 + x + 5) % 32] >> ((x + 3) % 8))
             & (bits[(y * 5 + x + 11) % 32] >> ((x + 6) % 8)) & 1 for x in range(10)] for y in range(12)]


def paint(image, box, colours, seed):
    rng = random.Random(seed)
    x0, y0, x1, y1 = box
    for y in range(y0, y1):
        for x in range(x0, x1):
            image.putpixel((x, y), colours[rng.randrange(len(colours))])


SCENE = [(30 + 7 * k, 90 + 3 * k, 40 + 5 * k) for k in range(20)]      # greens: the scene round the window
STONE = [(60 + 3 * k, 66 + 3 * k, 72 + 3 * k) for k in range(30)]      # greys: the window's textured ground


def stone(image, box, seed):
    """A textured ground shaded from top to bottom: each row's greys a few shades that move down slowly, one of
    them under half the row, so a line's greys are found near it and hardly anywhere else in the frame."""
    rng = random.Random(seed)
    x0, y0, x1, y1 = box
    for y in range(y0, y1):
        shades = STONE[(y - y0) // 8:(y - y0) // 8 + 3]
        for x in range(x0, x1):
            image.putpixel((x, y), rng.choices(shades, weights=(45, 30, 25))[0])


def frames(tmp_path, pages):
    """A frame for each page: a scene, a window over its top with a stone ground, and the page's two lines in
    white, 16 apart, each character in a 12 x 12 box."""
    screens = []
    for n, lines in enumerate(pages):
        image = PIL.new("RGB", (256, 224))
        paint(image, (0, 0, 256, 224), SCENE, n)
        stone(image, (0, 8, 256, 88), 100 + n)
        boxes = []
        for row, chars in enumerate(lines):
            for c, char in enumerate(chars):
                x0, y0 = 32 + 12 * c, 17 + 16 * row
                for y, line in enumerate(glyph(char)):
                    for x, ink in enumerate(line):
                        if ink:
                            image.putpixel((x0 + 1 + x, y0 + y), WHITE)
                boxes.append(Box(char, (x0, y0, 12, 12), False))
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (0, 13, 256, 64), (256, 224), boxes, (256, 224)))
    return screens


PAGES = [("abc", "cab"), ("bca", "abc"), ("cab", "bca")]


def test_text_on_a_textured_window_is_told_by_its_colour_and_lines_up(tmp_path):
    screens = frames(tmp_path, PAGES)
    images = [PIL.open(s.frame).convert("RGB") for s in screens]
    assert text_colour([(im, [b.rect for b in s.boxes], s.space) for im, s in zip(images, screens)]) == WHITE
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
