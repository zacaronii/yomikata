"""Gensou Suikoden II (games/ps1/SLPM-86168.lua): on a question, the game draws the answer under the cursor a pixel
higher than its cell, on either row; the other answer stands in its cell. Measured on the bar run's four question
screens and on the first question with the cursor moved down and back. Invented text."""

from test_script_gs2_layout import Game, Run, cell


def raised(c, r):
    x, y, w, h = cell(c, r)
    return [x, y - 1, w, h]


def test_the_answer_under_the_cursor_is_boxed_a_pixel_higher():
    game = Game()
    game.window(["あい", "かん"], state=0, choosing=1, cursor=0)
    run = Run(game)
    run.tick(2)
    (lay,) = run.layouts()
    assert lay["glyphs"] == [raised(0, 0), raised(1, 0), None, cell(0, 1), cell(1, 1)]
    assert lay["box"] == [22, 167, 24, 29]


def test_the_cursor_moving_down_lays_the_answers_out_again():
    game = Game()
    game.window(["あい", "かん"], state=0, choosing=1, cursor=0)
    run = Run(game)
    run.tick(2)
    game.window(["あい", "かん"], state=0, choosing=1, cursor=1)
    run.tick(1)
    *_, closed, lay = run.layouts()
    assert closed is None
    assert lay["glyphs"] == [cell(0, 0), cell(1, 0), None, raised(0, 1), raised(1, 1)]
    assert lay["box"] == [22, 168, 24, 27]
    assert run.said() == ["あい\nかん"]


def test_a_line_that_is_no_question_keeps_its_cells_whatever_the_cursor_byte_holds():
    game = Game()
    game.window(["あい"], cursor=0)
    run = Run(game)
    run.tick(2)
    (lay,) = run.layouts()
    assert lay["glyphs"] == [cell(0, 0), cell(1, 0)]
