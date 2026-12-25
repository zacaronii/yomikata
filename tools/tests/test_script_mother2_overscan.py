"""Mother 2's boxes on a picture with the console's overscan (256 by 239, as Snes9x gives with its crop off): the
space is the picture's and every box is 7 lines lower; on 224 lines nothing moves. The lines are made up."""

from test_script_mother2_layout import Game, boxes, glyphs


def lowered(text, places, down):
    return [None if b is None else (b[0], b[1] + down, b[2], b[3]) for b in boxes(text, places)]


def test_on_a_picture_with_the_overscan_the_boxes_are_seven_lines_lower():
    g = Game()
    g.r.picture(256, 239)
    (text,), (layout,) = g.show("◆はれた。", "　あめ　ゆき").run()
    assert tuple(layout["space"]) == (256, 239)
    assert glyphs(layout) == lowered(text, [(0, 0), (1, 0)], 7)
    assert tuple(layout["box"]) == (96, 14, 152, 64)


def test_on_224_lines_the_boxes_stay_where_they_were():
    g = Game()
    g.r.picture(256, 224)
    (text,), (layout,) = g.show("◆はれた。", "　あめ　ゆき").run()
    assert tuple(layout["space"]) == (256, 224) and glyphs(layout) == boxes(text, [(0, 0), (1, 0)])
    assert tuple(layout["box"]) == (96, 7, 152, 64)


def test_a_wide_picture_of_the_same_lines_counts_by_its_shape():
    g = Game()
    g.r.picture(512, 448)                                      # hi-res: still 224 lines' worth
    (text,), (layout,) = g.show("◆はれ").run()
    assert tuple(layout["space"]) == (256, 224) and glyphs(layout) == boxes(text, [(0, 0)])
