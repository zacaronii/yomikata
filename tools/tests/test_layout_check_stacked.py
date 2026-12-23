"""layout-check: two boxes of one screen on the same cell are a miss even where each shows its character's picture
(a script that boxes a repeated character at its first place). Invented glyphs, no game."""

import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge  # noqa: E402

INK, GROUND = (240, 240, 240), (0, 0, 40)
W, H = 16, 16


def glyph(char):
    """An invented picture: a frame of ink round a random fill, a pixel of blank at each side."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[1 <= x < W - 1 and 1 <= y < H - 1 and (x in (1, W - 2) or y in (1, H - 2) or
             bool((bits[(y * W + x) % 32] >> ((x + y) % 8)) & 1)) for x in range(W)] for y in range(H)]


def page(tmp_path, n, lines, place=lambda k, c, row, x, y: (x, y, W, H)):
    image = PIL.new("RGB", (320, 240), GROUND)
    boxes = []
    for row, chars in enumerate(lines):
        for c, char in enumerate(chars):
            x0, y0 = 32 + W * c, 160 + 24 * row
            for y, bits in enumerate(glyph(char)):
                for x, on in enumerate(bits):
                    if on:
                        image.putpixel((x0 + x, y0 + y), INK)
            boxes.append(Box(char, place(len(boxes), char, row, x0, y0), False))
    path = tmp_path / f"p{n:02}.png"
    image.save(path)
    return Screen(f"p{n:02}", path, "layout", None, (320, 240), boxes, (320, 240))


def test_repeats_stacked_on_the_first_cell_are_misses(tmp_path):
    # A script that finds a character's cell by searching the line boxes every repeat at its first one.
    pages = [["aaabcd", "efgg"], ["baacdd", "gfea"], ["cdab", "aeeg"]]

    def first(lines):
        seen = {}

        def place(k, c, row, x, y):
            return seen.setdefault(c, (x, y, W, H))
        return place
    screens = [page(tmp_path, n, p, first(p)) for n, p in enumerate(pages)]
    judge(screens)
    assert sum(s.counts()["misses"] for s in screens) > 0
    assert any(b.verdict == "stacked" for s in screens for b in s.boxes)     # all "line up" without the check
