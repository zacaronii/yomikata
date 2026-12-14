"""Mother 2's script and the texts said before the last one that still stand in the window: their boxes come in the
layout's `earlier`. The lines are made up."""

from test_script_mother2_layout import CELL, SCREEN, Game, boxes, glyphs


class Told(Game):
    """The game, and each text said by its number."""

    def __init__(self):
        super().__init__()
        self.texts, self.layouts = {}, []

    def run(self, frames=25):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        events = self.r.take()
        self.texts.update({e["seq"]: e for k, e in events if k == "text"})
        self.layouts = [e for k, e in events if k == "layout"]
        return [e["text"] for k, e in events if k == "text"], self.layouts

    def shown(self):
        """The last layout: the latest text and its boxes, and the same for each earlier one."""
        layout = self.layouts[-1]
        for one in layout.get("earlier", []):
            assert one["id"] == self.texts[one["seq"]]["id"] and one["seq"] < layout["seq"]
        return [(self.texts[one["seq"]]["text"], glyphs(one)) for one in [layout, *layout.get("earlier", [])]]


def at(text, *places):
    return text, boxes(text, places)


def test_a_pause_after_the_first_row_leaves_it_its_boxes():
    g = Told()
    g.show("◆はれた。").run()
    assert g.shown() == [at("◆はれた。", (0, 0))] and "earlier" not in g.layouts[-1]
    said, _ = g.show("◆はれた。", "◆あめ", "　ゆき").run()
    assert said == ["◆あめ\n　ゆき"]
    assert g.shown() == [at("◆あめ\n　ゆき", (1, 0), (2, 0)), at("◆はれた。", (0, 0))]
    assert g.run(100) == ([], [])                              # nothing changed: not reported again


def test_a_pause_within_a_row_shares_the_row():
    g = Told()
    g.show("◆はれ").run()
    g.show("◆はれた。").run()
    assert g.shown() == [at("た。", (0, 3)), at("◆はれ", (0, 0))]


def test_earlier_rows_go_up_with_the_others_until_they_leave():
    g = Told()
    g.show("◆はれ").run()
    g.show("◆はれ", "◆あめ").run()
    g.show("◆はれ", "◆あめ", "◆ゆき").run()
    assert g.shown() == [at("◆ゆき", (2, 0)), at("◆はれ", (0, 0)), at("◆あめ", (1, 0))]
    g.show("◆あめ", "◆ゆき").run(1)                            # the window scrolls
    assert g.shown() == [at("◆ゆき", (1, 0)), at("◆あめ", (0, 0))]
    g.show("◆あめ", "◆ゆき", "◆かぜ").run()
    assert g.shown() == [at("◆かぜ", (2, 0)), at("◆あめ", (0, 0)), at("◆ゆき", (1, 0))]


def test_an_earlier_text_of_two_rows_keeps_the_one_still_there():
    g = Told()
    g.show("◆はれ", "　あめ").run()
    g.show("　あめ", "◆ゆき").run()
    assert g.shown() == [at("◆ゆき", (1, 0)), at("◆はれ\n　あめ", None, (0, 0))]


def test_a_question_keeps_its_boxes_beside_its_answers_and_after_them():
    g = Told()
    g.show("◆いく？").run()
    said, _ = g.show("◆いく？", "　▶はい　　いいえ").run()
    assert said == ["　▶はい　　いいえ"]
    assert g.shown() == [at("　▶はい　　いいえ", (1, 0)), at("◆いく？", (0, 0))]
    g.show("◆いく？").run(1)                                   # answered: the question still stands
    assert g.shown() == [at("　▶はい　　いいえ", None), at("◆いく？", (0, 0))]
    said, _ = g.show("◆いく？", "◆はれた。").run()
    assert said == ["◆はれた。"]
    assert g.shown() == [at("◆はれた。", (1, 0)), at("◆いく？", (0, 0))]


def test_a_moved_cursor_s_row_said_anew_takes_the_cells_it_stands_in():
    g = Told()
    g.show("◆いく？", "　▶はい　　いいえ").run()
    said, _ = g.show("◆いく？", "　　はい　▶いいえ").run()
    assert said
    cells = [b for _, some in g.shown() for b in some if b]
    assert len(cells) == len(set(cells))                       # no character has two texts' boxes


def test_covered_characters_have_none_and_come_back():
    g = Told()
    g.show("◆はれた。").run()
    g.show("◆はれた。", "◆あめ").run()
    for row in (2, 3):
        g.put(SCREEN + 64 * row + 2 * 15, 0x3C12, 0x2000 + CELL["か"])
    g.run(1)
    want = boxes("◆はれた。", [(0, 0)])
    assert g.shown() == [at("◆あめ", (1, 0)), ("◆はれた。", want[:2] + [None, None] + want[4:])]
    g.put(SCREEN + 64 * 2 + 2 * 13, *[0x3C12] * 17)            # the whole row: the text isn't given
    g.run(1)
    assert g.shown() == [at("◆あめ", (1, 0))]
    g.show("◆はれた。", "◆あめ").run(1)
    assert g.shown() == [at("◆あめ", (1, 0)), at("◆はれた。", (0, 0))]


def test_the_same_words_twice_are_two_texts_with_their_own_rows():
    g = Told()
    g.show("◆はれ").run()
    g.show("◆はれ", "◆はれ").run()
    first, second = sorted(g.texts)
    assert g.texts[first]["id"] == g.texts[second]["id"]
    assert g.shown() == [at("◆はれ", (1, 0)), at("◆はれ", (0, 0))]
    assert (g.layouts[-1]["seq"], [e["seq"] for e in g.layouts[-1]["earlier"]]) == (second, [first])
    g.show("◆はれ").run(1)                                     # scrolled: the second stands where the first did
    assert g.shown() == [at("◆はれ", (0, 0))] and g.layouts[-1]["seq"] == second


def test_the_same_words_in_every_row_scroll_as_one():
    g = Told()
    g.show("◆はれ").run()
    g.show("◆はれ", "◆はれ").run()
    g.show("◆はれ", "◆はれ", "◆はれ").run()
    one, two, three = sorted(g.texts)
    g.show("◆はれ", "◆はれ").run(1)
    assert g.layouts[-1]["seq"] == three and g.shown()[0] == at("◆はれ", (1, 0))
    assert [e["seq"] for e in g.layouts[-1]["earlier"]] == [two] and g.shown()[1] == at("◆はれ", (0, 0))


def test_a_closed_window_and_a_loaded_state_forget_them():
    g = Told()
    for forget in (lambda: g.show().run(), g.r.state_loaded):
        g.show("◆はれ").run()
        g.show("◆はれ", "◆あめ").run()
        assert len(g.shown()) == 2
        forget()
        g.run(1)
        g.show("◆ゆき").run()
        assert g.shown() == [at("◆ゆき", (0, 0))]


def test_another_page_leaves_nothing_of_the_one_before():
    g = Told()
    g.show("◆はれ").run()
    g.show("◆はれ", "◆あめ").run()
    said, layouts = g.show("はな", "そら", "うみ").run(1)
    assert said == [] and len(layouts) == 1 and layouts[0].get("closed")
    g.run()
    assert g.shown() == [at("はな\nそら\nうみ", (0, 0), (1, 0), (2, 0))]
