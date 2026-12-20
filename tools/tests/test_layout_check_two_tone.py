"""layout-check on text drawn in two colours, an ink and a shadow beside it, as a window's text often is: the shadow
is taken for ink wherever it shows, though one window's ground is a shade lighter than another's and the shadow
passes for a shade of the darker one; and on windows whose rows the text takes most of (a window shaded from top to
bottom with a stroke drawn across the line, a ground dithered in two shades under dense text), the ink is still
told from the ground. Invented glyph pictures, no game."""

import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge  # noqa: E402

INK, SHADOW = (40, 40, 40), (184, 184, 184)
LIGHT, DARK = (232, 232, 224), (224, 224, 216)        # two windows' grounds: the shadow 48 from one, 40 from the other


def glyph(char):
    """An invented 9 x 13 picture for a character: a third of it ink, from a hash, never on its last row or column
    (the shadow's)."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[x < 8 and y < 12 and (bits[(y * 8 + x) % 32] >> ((x + y) % 8)) & (bits[(y + 3 * x) % 32] >> (x % 8)) & 1
             for x in range(9)] for y in range(13)]


def draw(image, x0, y0, char, ink=INK, shadow=SHADOW):
    """The character's ink, and its shadow a pixel right and below where that isn't ink."""
    g = glyph(char)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on:
                image.putpixel((x0 + x, y0 + y), ink)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on and not g[y + 1][x + 1] if y < 12 and x < 8 else False:
                image.putpixel((x0 + x + 1, y0 + y + 1), shadow)


def screen(tmp_path, n, lines, paint, drawn=True, **colours):
    """A frame: `paint` lays the window's ground, then each line's characters (where `drawn`), in 12 x 16 boxes
    from x 16."""
    image = PIL.new("RGB", (256, 224), (0, 0, 0))
    paint(image)
    boxes = []
    for row, chars in enumerate(lines):
        y0 = 24 + 16 * row
        for c, char in enumerate(chars):
            if drawn:
                draw(image, 16 + 12 * c + 1, y0 + 1, char, **colours)
            boxes.append(Box(char, (16 + 12 * c, y0, 12, 16), False))
    path = tmp_path / f"f{n:02}.png"
    image.save(path)
    return Screen(f"f{n:02}", path, "layout", (8, 16, 240, 48), (256, 224), boxes, (256, 224))


def plain(colour):
    def paint(image):
        for y in range(16, 64):
            for x in range(8, 248):
                image.putpixel((x, y), colour)
    return paint


PAGES = ["abcdefgh", "cdefghab", "efghabcd"]


def test_a_shadow_is_ink_on_a_lighter_window_and_a_darker_one(tmp_path):
    screens = [screen(tmp_path, n, [page], plain(LIGHT if n % 2 else DARK)) for n, page in enumerate(PAGES * 2)]
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
    assert all(any(b.mask[1 + y][1 + x + 1] for y in range(12) for x in range(8)) for b in screens[0].boxes)


def shaded(image):
    """A window shaded from top to bottom, a blue a step lighter every two rows."""
    for y in range(16, 64):
        for x in range(8, 248):
            image.putpixel((x, y), (24, 40 + 4 * ((y - 16) // 2), 120 + 4 * ((y - 16) // 2)))


def test_a_row_the_text_takes_most_of_takes_a_near_rows_ground(tmp_path):
    """A short line whose characters share a stroke across them (their fifth row all ink, white with a brown shadow):
    that row's white is half the line, but it's ink."""
    def stroke(image):
        shaded(image)
    screens = []
    for n, page in enumerate(["abc", "bca", "cab", "abc"]):
        s = screen(tmp_path, n, [page], stroke, ink=(248, 248, 248), shadow=(112, 104, 96))
        image = PIL.open(s.frame).convert("RGB")
        for x in range(16, 16 + 12 * len(page)):
            image.putpixel((x, 24 + 5), (248, 248, 248))
        image.save(s.frame)
        screens.append(s)
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
    assert all(all(b.mask[5]) for s in screens for b in s.boxes)


def dithered(image):
    """A ground of two shades a step apart, in a checker."""
    for y in range(16, 64):
        for x in range(8, 248):
            image.putpixel((x, y), (232, 232, 224) if (x + y) % 2 else (224, 232, 216))


def test_dense_text_on_a_dithered_ground_is_told_from_it(tmp_path):
    """Characters whose ink is the commonest colour on some rows, with a shadow: the ground is the two shades
    together, and the shadow ink."""
    def dense(char):
        return [[x < 8 and y < 12 and (x + y + ord(char)) % 3 != 0 for x in range(9)] for y in range(13)]
    screens = []
    for n, page in enumerate(["abc", "bca", "cab", "abc"]):
        s = screen(tmp_path, n, [page], dithered, drawn=False)
        image = PIL.open(s.frame).convert("RGB")
        for c, char in enumerate(page):
            g = dense(char)
            for y, row in enumerate(g):
                for x, on in enumerate(row):
                    if on:
                        image.putpixel((16 + 12 * c + 1 + x, 25 + y), INK)
                    elif y and x and g[y - 1][x - 1]:
                        image.putpixel((16 + 12 * c + 1 + x, 25 + y), SHADOW)
        image.save(s.frame)
        screens.append(s)
    judge(screens)
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}
    for s in screens:
        for b in s.boxes:
            g = dense(b.char)
            want = [[bool(g[y][x] or (y and x and g[y - 1][x - 1])) for x in range(9)] for y in range(13)]
            assert all(b.mask[1 + y][1 + x] == want[y][x] for y in range(13) for x in range(9))
