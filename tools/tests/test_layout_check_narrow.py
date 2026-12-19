"""layout-check on a plain window with a glyph so narrow its ink is most of its box (an invented "!", 2 pixels across,
in a box as wide as its stroke): the box's own commonest colour is the ink, so the ground is its line of text's, the
window's colour that shows in the box too, and the "!" lines up rather than being taken as cut. A box on a cell of its
own colour, where the window's doesn't show, keeps its own ground. Invented glyph pictures, no game."""

import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge  # noqa: E402

WHITE, BLUE, GOLD = (248, 248, 248), (0, 32, 136), (200, 160, 40)


def glyph(char):
    """An invented picture: "!" a 2 x 12 stroke and dot (white but for a gap); any other an 8 x 12 one from a hash,
    a quarter of it ink, with a blank column on each side."""
    if char == "!":
        return [[0, 0] if y in (8, 9) else [1, 1] for y in range(12)]
    bits = hashlib.sha256(char.encode()).digest()
    return [[1 if 0 < x < 7 and (bits[(y * 7 + x) % 32] >> (x % 8)) & 3 == 3 else 0 for x in range(8)]
            for y in range(12)]


def frames(tmp_path, pages, cell=None):
    """A frame for each page: a blue window, each line's glyphs from x 16 side by side in boxes as wide as their
    pictures; `cell` (a character) is drawn on a gold cell of its own, its box the cell."""
    screens = []
    for n, lines in enumerate(pages):
        image = PIL.new("RGB", (240, 160), BLUE)
        boxes = []
        for row, chars in enumerate(lines):
            x0, y0 = 16, 100 + 16 * row
            for char in chars:
                picture = glyph(char)
                w = len(picture[0])
                for y, line in enumerate(picture):
                    for x, ink in enumerate(line):
                        image.putpixel((x0 + x, y0 + y), WHITE if ink else (GOLD if char == cell else BLUE))
                boxes.append(Box(char, (x0, y0, w, 12), False))
                x0 += w + 1
        path = tmp_path / f"f{n:02}.png"
        image.save(path)
        screens.append(Screen(f"f{n:02}", path, "layout", (16, 100, 200, 28), (240, 160), boxes, (240, 160)))
    return screens


PAGES = [("ab!cd", "e!fgh"), ("cd!ef!", "gh!ab"), ("!abc", "defg!h")]


def test_a_glyph_whose_ink_is_most_of_its_box_lines_up(tmp_path):
    screens = frames(tmp_path, PAGES)
    judge(screens)
    marks = [b for s in screens for b in s.boxes if b.char == "!"]
    assert marks and not any(b.cut for b in marks)
    assert {b.verdict for b in marks} == {"lines up"}
    assert {b.verdict for s in screens for b in s.boxes} == {"lines up"}


def test_a_box_on_a_cell_of_its_own_keeps_its_own_ground(tmp_path):
    screens = frames(tmp_path, PAGES, cell="c")
    judge(screens)
    cells = [b for s in screens for b in s.boxes if b.char == "c"]
    assert cells and {b.verdict for b in cells} == {"lines up"}
