"""layout-check on a font that fills its pen's cell, its shadow a pixel past it into the next cell and the next row:
without a bleed many boxes are cut by the shadow; with one (`bleed`, or the script's `-- layout-check: bleed N` line)
the same boxes line up, and boxes put a few pixels off don't (told by their pictures, which change with
the characters beside them, as the cut test can't tell ink that runs into another box). Invented glyph pictures, no
game."""

import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge, script_bleed  # noqa: E402

INK, SHADOW, GROUND = (250, 250, 250), (40, 40, 160), (0, 0, 16)
W, H = 12, 14           # the pen's cell: the glyph takes all of it, its shadow a pixel right and below


def glyph(char):
    """An invented W x H picture for a character, from a hash: a third of it ink, from its second column and row to
    its cell's last, so that its shadow runs a pixel into the next cell and the row below."""
    bits = hashlib.sha256(char.encode()).digest()
    g = [[x > 0 and y > 0 and bool((bits[(y * W + x) % 32] >> ((x + 2 * y) % 8))
                                   & (bits[(3 * y + x) % 32] >> (x % 8)) & 1)
          for x in range(W)] for y in range(H)]
    for x in range(1, W):
        g[H - 1][x] = x % 3 == 0
    for y in range(1, H):
        g[y][W - 1] = y % 3 == 1
    return g


def draw(image, x0, y0, char):
    g = glyph(char)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on and not (y + 1 < H and x + 1 < W and g[y + 1][x + 1]):
                image.putpixel((x0 + x + 1, y0 + y + 1), SHADOW)
    for y, row in enumerate(g):
        for x, on in enumerate(row):
            if on:
                image.putpixel((x0 + x, y0 + y), INK)


def screen(tmp_path, n, lines, shift=(0, 0)):
    image = PIL.new("RGB", (256, 224), GROUND)
    boxes = []
    for row, chars in enumerate(lines):
        y0 = 24 + H * row
        for c, char in enumerate(chars):
            draw(image, 16 + W * c, y0, char)
            boxes.append(Box(char, (16 + W * c + shift[0], y0 + shift[1], W, H), False))
    path = tmp_path / f"f{n:02}.png"
    image.save(path)
    return Screen(f"f{n:02}", path, "layout", (8, 16, 240, 64), (256, 224), boxes, (256, 224))


# Each character beside different ones from page to page, as in a game's text.
PAGES = [["abcdefgh", "hgfedcba"], ["acegbdfh", "dahebfcg"], ["bhdgafce", "gcbfhaed"]]


def counts(screens):
    out = {}
    for s in screens:
        for k, v in s.counts().items():
            out[k] = out.get(k, 0) + v
    return out


def test_a_shadow_past_the_cell_cuts_boxes_without_a_bleed(tmp_path):
    screens = [screen(tmp_path, n, page) for n, page in enumerate(PAGES * 2)]
    judge(screens)
    assert counts(screens)["misses"] >= counts(screens)["boxes"] // 4


def test_with_a_bleed_of_a_pixel_the_same_boxes_line_up(tmp_path):
    screens = [screen(tmp_path, n, page) for n, page in enumerate(PAGES * 2)]
    judge(screens, bleed=1)
    assert counts(screens)["misses"] == 0
    assert counts(screens)["lines up"] == counts(screens)["boxes"]


@pytest.mark.parametrize("shift", [(3, 0), (0, 4), (6, 0)])
def test_boxes_put_off_dont_line_up_with_a_bleed(tmp_path, shift):
    screens = [screen(tmp_path, n, page, shift) for n, page in enumerate(PAGES * 2)]
    judge(screens, bleed=1)
    found = counts(screens)
    assert found["lines up"] < found["boxes"] // 2 and found["misses"] > 0


def test_a_scripts_own_line_gives_its_bleed(tmp_path):
    with_line = tmp_path / "a.lua"
    with_line.write_text("-- reader: title x\n-- layout-check: bleed 2\nlocal a = 1\n", encoding="utf-8")
    without = tmp_path / "b.lua"
    without.write_text("-- reader: title x\nlocal a = 1\n", encoding="utf-8")
    assert script_bleed(with_line) == 2
    assert script_bleed(without) == 0
    assert script_bleed(tmp_path / "missing.lua") == 0
