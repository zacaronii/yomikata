"""lib/yarudora_canvas.lua: a blank inside a line moves the pen 6 dots, draws nothing and gets no box, and the line is
still laid out once the other cells have ink (before, it never was); a row ends once the pen reaches 21 characters
in, so a row with a blank holds 21 characters and the blank. Vol. 3's script; invented text."""

import struct

from test_script_yarudora3_layout import Game, Run


def ink(game: Game, places):
    for row, x in places:
        cx, cy = x + 5, 16 * row + 5
        u, page = (64 + cx, 384) if cx < 192 else (cx - 192, 448)
        a = 2 * ((256 + 80 + cy) * 1024 + page + u // 4)
        struct.pack_into("<H", game.vram, a, struct.unpack_from("<H", game.vram, a)[0] | 1 << 4 * (u % 4))


def boxes(places):
    return [None if p is None else [26 + p[1], 182 + 16 * p[0], 12, 16] for p in places]


def test_a_blank_inside_the_line_is_half_a_cell_and_gets_no_box():
    game = Game()
    run = Run(game)
    game.type("「あ　い」")
    run.tick(3)
    assert run.said() == ["「あ　い」"]
    places = [(0, 0), (0, 12), None, (0, 30), (0, 42)]
    game.typed()
    ink(game, [p for p in places if p])
    run.tick(10)
    (lay,) = run.layouts()
    assert lay["glyphs"] == boxes(places) and lay["box"] == [26, 182, 54, 16]


def test_a_row_with_a_blank_holds_21_characters_and_the_blank():
    line = "「" + "あ" * 9 + "　" + "い" * 11 + "」"      # the closing bracket would start at 258: it wraps one in
    game = Game()
    run = Run(game)
    game.type(line)
    run.tick(3)
    places = [(0, 12 * c) for c in range(10)] + [None] + [(0, 126 + 12 * c) for c in range(11)] + [(1, 12)]
    game.typed()
    ink(game, [p for p in places if p])
    run.tick(10)
    assert run.layouts()[0]["glyphs"] == boxes(places)
