"""layout-check against Devil Survivor's layout, on made-up pictures and lines: the game draws its own "！？" in one
cell, which the script says as two characters and gives both that cell (games/nds/CVIJ.lua). Two characters side by
side on the very same cell aren't "stacked"; two boxes of one window on one cell otherwise still are."""
import hashlib

import pytest

PIL = pytest.importorskip("PIL.Image")

from yomikata.layoutcheck import Box, Screen, judge  # noqa: E402
from test_script_cvi_layout import page, run  # noqa: E402

INK, GROUND = (240, 240, 240), (0, 0, 40)


def picture(key, w, h):
    bits = hashlib.sha256(key.encode()).digest()
    return [[1 <= x < w - 2 and 1 <= y < h - 2 and bool((bits[(y * w + x) % 32] >> ((x + y) % 8)) & 1)
             for x in range(w)] for y in range(h)]


def screen(tmp_path, n, line):
    """The script's own layout for `line`, on a frame where each cell shows one invented picture (the pair's cell
    one picture for both, as the game draws it)."""
    texts, lays = run(page(line))
    (said,), (lay,) = texts, lays
    image = PIL.new("RGB", tuple(lay["space"]), GROUND)
    boxes, drawn = [], set()
    for char, rect in zip(said["text"], lay["glyphs"]):
        if not rect:
            continue
        x0, y0, w, h = rect
        key = "pair" if char in "！？" else char
        if (x0, y0) not in drawn:
            drawn.add((x0, y0))
            for y, bits in enumerate(picture(key, w, h)):
                for x, on in enumerate(bits):
                    if on:
                        image.putpixel((x0 + x, y0 + y), INK)
        boxes.append(Box(char, tuple(rect), False, window=lay["window"]))
    path = tmp_path / f"s{n}.png"
    image.save(path)
    return Screen(f"s{n}", path, "layout", None, tuple(lay["space"]), boxes, tuple(lay["space"])), said["text"]


def enc(s):
    return s.encode("cp932")


def test_a_pair_the_game_draws_in_one_cell_is_no_miss(tmp_path):
    pair = b"\x82\x40"                                           # the game's own one-cell sign
    lines = [enc("あいう") + pair + enc("えお"), enc("おえ") + pair + enc("ういあ"), enc("うあ") + pair + enc("おいえ")]
    screens = []
    for n, line in enumerate(lines):
        s, text = screen(tmp_path, n, line)
        assert "！？" in text
        screens.append(s)
    first = screens[0].boxes
    assert first[3].char == "！" and first[4].char == "？" and first[3].rect == first[4].rect   # one cell, by design
    judge(screens)
    assert all(s.counts()["misses"] == 0 for s in screens), [[(b.char, b.verdict) for b in s.boxes] for s in screens]


def test_two_boxes_on_one_cell_apart_are_still_stacked(tmp_path):
    screens = []
    for n, line in enumerate([enc("あいうえお"), enc("おえういあ"), enc("うあおいえ")]):
        s, _ = screen(tmp_path, n, line)
        screens.append(s)
    boxes = screens[0].boxes
    boxes[3] = Box(boxes[3].char, boxes[1].rect, False, window=boxes[3].window)   # not beside the box it lies on
    judge(screens)
    assert boxes[1].verdict == "stacked" and boxes[3].verdict == "stacked"


def test_a_doubled_character_boxed_twice_on_one_cell_is_still_stacked(tmp_path):
    """A repeated character side by side (as …… or ！！) boxed at its first cell both times is a wrong layout: the
    exemption is for two different characters only. Invented glyphs, on test_layout_check_stacked.py's helpers."""
    from test_layout_check_stacked import page, W, H

    def first(lines):
        seen = {}

        def place(k, c, row, x, y):
            return seen.setdefault(c, (x, y, W, H))
        return place
    pages = [["aabcd", "efg"], ["bccda", "gfe"], ["cdeeb", "agf"]]
    screens = [page(tmp_path, n, p, first(p)) for n, p in enumerate(pages)]
    judge(screens)
    assert all(s.counts()["misses"] > 0 for s in screens), [[(b.char, b.verdict) for b in s.boxes] for s in screens]
