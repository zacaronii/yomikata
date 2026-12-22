"""layout-check on light glyphs with a near-black edge over a black window: the edge stands out inside the boxes as
much as the light ink does, but it is a shade of the ground; taken as the text's colour, the black round every glyph
would count as ink at each box's border and cut every box. The text's colour is never one whose shades make a good
part of the ground round the lines. Invented glyph pictures, no game."""

import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, SAME, judge, text_colours  # noqa: E402

INK, EDGE, GROUND = (90, 220, 230), (0, 8, 8), (0, 0, 0)
W, H = 17, 18


def glyph(char):
    """An invented picture filling most of its cell (a column and a row left blank at each side), half of it ink."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[1 <= x < W - 1 and 1 <= y < H - 1 and bool((bits[(y * W + x) % 32] >> ((x + y) % 8)) & 1)
             for x in range(W)] for y in range(H)]


def draw(image, x0, y0, char):
    g = glyph(char)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    u, v = x + dx, y + dy
                    if 0 <= u < W and 0 <= v < H and not g[v][u]:
                        image.putpixel((x0 + u, y0 + v), EDGE)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on:
                image.putpixel((x0 + x, y0 + y), INK)


def screen(tmp_path, n, lines):
    image = PIL.new("RGB", (400, 240), GROUND)
    boxes = []
    for row, chars in enumerate(lines):
        y0 = 60 + 27 * row
        for c, char in enumerate(chars):
            draw(image, 48 + W * c, y0, char)
            boxes.append(Box(char, (48 + W * c, y0, W, H), False))
    path = tmp_path / f"d{n:02}.png"
    image.save(path)
    return Screen(f"d{n:02}", path, "layout", (40, 50, 320, 80), (400, 240), boxes, (400, 240))


PAGES = [["abcdefgh", "hgfedcba"], ["acegbdfh", "dahebfcg"], ["bhdgafce", "gcbfhaed"]]


def frames(screens):
    return [(PIL.open(s.frame).convert("RGB"), [b.rect for b in s.boxes], s.space) for s in screens]


def test_the_dark_edge_is_not_taken_for_the_text(tmp_path):
    screens = [screen(tmp_path, n, page) for n, page in enumerate(PAGES * 2)]
    for colour in text_colours(frames(screens)):
        assert max(abs(a - b) for a, b in zip(colour, GROUND)) > SAME


def test_boxes_on_light_glyphs_over_black_are_not_cut(tmp_path):
    screens = [screen(tmp_path, n, page) for n, page in enumerate(PAGES * 2)]
    judge(screens)
    assert sum(b.cut for s in screens for b in s.boxes) == 0
    assert sum(s.counts()["misses"] for s in screens) == 0
