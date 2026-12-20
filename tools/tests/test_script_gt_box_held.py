"""Ghost Trick (games/nds/BGTJ.lua): while a box types, AT also stops on a change of colour (0xFF05 and its word);
those stops are held and the box is said once, whole, when AT stands on its end. Invented text."""

import os

import pytest

from yomikata import reader as rd

from test_script_gt_layout import SCENE, memory, run
from test_scripts import ghost_trick_words

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

BOX, ROW, COLOUR = 0xFF02, 0xFF01, 0xFF05
HEAD = ghost_trick_words(0xFF2D, 1, 0, "あい")
MID = HEAD + ghost_trick_words(COLOUR, 6, "うえ")
PAGE = MID + ghost_trick_words(ROW, COLOUR, 15, "かき", BOX)


def test_stops_on_a_change_of_colour_are_held_and_the_box_said_whole():
    stops = [SCENE + len(HEAD), SCENE + len(MID) + 2, SCENE + len(PAGE) - 2]
    pen = (8 + 14, 20)
    texts, lays = run([memory(PAGE, SCENE)] + [memory(PAGE, at, pen=pen) for at in stops for _ in range(2)])
    assert [t["text"] for t in texts] == ["あいうえ\nかき"]
    assert len(lays) == 1 and len(lays[0]["glyphs"]) == 7


def test_a_box_whose_end_is_never_reached_says_nothing():
    texts, lays = run([memory(PAGE, SCENE), memory(PAGE, SCENE + len(HEAD)), memory(PAGE, SCENE + len(MID) + 2)])
    assert texts == [] and lays == []
