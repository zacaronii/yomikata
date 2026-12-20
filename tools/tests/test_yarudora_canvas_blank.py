"""lib/yarudora_canvas.lua: a blank inside a line takes its cell but draws nothing, so it gets no box, and the line is
still laid out once the other cells have ink (before, it never was). Vol. 3's script; invented text."""

from test_script_yarudora3_layout import Game, Run, cells


def test_a_blank_inside_the_line_gets_no_box_and_does_not_hold_the_line_back():
    game = Game()
    run = Run(game)
    game.type("「あ　い」")
    run.tick(3)
    assert run.said() == ["「あ　い」"]
    game.typed()
    game.ink([(0, 0), (0, 1), (0, 3), (0, 4)])
    run.tick(10)
    (lay,) = run.layouts()
    want = cells(26, 182, [(0, 0), (0, 1)]) + [None] + cells(26, 182, [(0, 3), (0, 4)])
    assert lay["glyphs"] == want and lay["box"] == [26, 182, 60, 16]


def test_a_blank_still_counts_toward_the_wrap():
    line = "「" + "あ" * 9 + "　" + "い" * 11 + "」"      # 23: the blank is the 11th cell, the last two wrap one in
    game = Game()
    run = Run(game)
    game.type(line)
    run.tick(3)
    places = [(0, c) for c in range(21)] + [(1, 1), (1, 2)]
    game.typed()
    game.ink([p for p in places if p != (0, 10)])
    run.tick(10)
    glyphs = run.layouts()[0]["glyphs"]
    assert glyphs[10] is None and glyphs[21:] == cells(26, 182, [(1, 1), (1, 2)])

