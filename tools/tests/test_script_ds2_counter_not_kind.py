"""Devil Survivor 2 (games/nds/TDVJ.lua): the word at +0x0C of the window's object counts the frames since the page
typed out, so it is no gate: a talk page is laid out on the frame it is said whatever the word holds, and a question
in its own box is kept out by its answers' count alone. Invented text."""

from test_script_ds2_choice_layout import with_answers
from test_script_devil_survivor_2_layout import memory, run


def counting(answers=0):
    return [with_answers(memory("そら", 4, kind=0), answers)] + \
        [with_answers(memory("そら", kind=k), answers) for k in range(0, 14)]


def test_a_talk_page_is_laid_out_on_its_saying_frame_while_the_word_counts():
    texts, lays = run(counting())
    assert [t["text"] for t in texts] == ["そら"]
    assert [lay["glyphs"] for lay in lays] == [[[18, 336, 13, 14], [31, 336, 13, 14]]]


def test_a_question_with_answers_is_not_whatever_the_word_holds():
    texts, lays = run(counting(answers=2))
    assert len(texts) == 1 and lays == []
