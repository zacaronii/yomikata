"""`yomikata regress` names every game with bar screens its script says nothing over, and never counts one as a
pass. The readings are made up."""
from yomikata.regress import FRAMES, Report, Row, judge, markdown


def row(gid, snap, agreement, length, error=None):
    return Row(gid, snap, agreement, f"{gid}{snap}{length}", length, error)


ROWS = [row("SPEAKS", "a-0", 1.0, 9), row("SPEAKS", "a-1", 0.9, 7),
        row("HALF", "b-0", 1.0, 5), row("HALF", "b-1", 0.0, 0),
        row("MUTE", "c-0", 0.0, 0), row("MUTE", "c-1", 0.0, 0),
        row("BROKEN", "d-0", None, 0, "no such module")]


def section(text):
    return text.split("## Read nothing")[1].split("\n## ")[0]


def test_every_game_with_a_silent_screen_is_named_with_how_many():
    told = section(markdown(Report(rows=ROWS), "d"))
    assert "- HALF: 1 of 2 screens: loads, and says nothing (b-1)" in told
    assert "- MUTE: 2 of 2 screens: loads, and says nothing\n" in told
    assert "- BROKEN: 1 of 1 screens: no such module" in told
    assert "SPEAKS" not in told


def test_the_counts_keep_them_apart_from_those_that_agree():
    text = markdown(Report(rows=ROWS), "d")
    assert "4 screens of 3 games read nothing, and aren't checked." in text
    assert "| HALF | 2 | 0 | 1 | 1 | 0 | 0 |" in text and "| MUTE | 2 | 0 | 0 | 2 | 0 | 0 |" in text


def test_silent_before_and_silent_now_is_still_named():
    _, baseline = judge(ROWS, {})
    report, _ = judge(ROWS, baseline)
    assert not report.fell and not report.changed and set(report.silent) == {"HALF", "MUTE", "BROKEN"}


def test_no_section_where_all_speak():
    assert "## Read nothing" not in markdown(Report(rows=ROWS[:2]), "d")


def test_a_script_that_waits_seconds_for_the_page_to_stand_has_the_time():
    assert FRAMES >= 300
