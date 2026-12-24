"""check.agreement takes width aside as it takes spaces aside: a picture doesn't show whether a letter or digit is
full-width or half-width, so a reader writing ３００ as 300 agrees. The lines are written for the test."""

from yomikata.check import agreement


def test_full_width_digits_and_letters_read_as_half_width_agree():
    assert agreement("ばんごう３００のＡ－ＢＣ", ["ばんごう300のA－BC"]) == 1.0
    assert agreement("ＡＢＣ", ["ABC"]) == 1.0


def test_a_wrong_character_still_counts_against():
    assert agreement("そらがあおい", ["そらがあかい"]) < 1.0


def test_spaces_are_still_aside():
    assert agreement("そら　が", ["そら が"]) == 1.0
