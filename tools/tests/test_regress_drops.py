"""What the nightly check calls a fall: a screen read worse than at its best, text its rows don't have, a screen not
read any more; and a night with nothing to read. Numbers and made-up names only."""

import json

import pytest

from yomikata import cli
from yomikata.inbox import Library
from yomikata.regress import NothingRead, Row, judge, markdown, regress, summary


def row(agreement, hash="a", length=20, snap="s", rows=20, **more):
    return Row("GXXJ01", snap, agreement, hash, length, rows=rows, **more)


def nights(*rows, accept=()):
    """The rows of one screen, a night each, the last with `accept`: the last report, and the baseline after it."""
    base, report = {}, None
    for n, r in enumerate(rows):
        report, base = judge([r], base, accept if n == len(rows) - 1 else ())
    return report, base


def test_a_drop_is_a_fall_and_not_the_next_baseline():
    report, base = nights(row(1.0, "a"), row(0.8, "b", 16))
    assert report.failed and base["GXXJ01/s"]["agreement"] == 1.0
    assert "GXXJ01 s: 1.0 -> 0.80 (agrees less)" in markdown(report, "d")
    again, _ = judge([row(0.8, "b", 16)], base)
    assert again.failed                                                     # and is said again the next night


def test_a_drop_below_agreeing_is_a_fall_however_small_and_one_that_never_agreed_can_fall():
    assert nights(row(0.82, "a", 16), row(0.79, "b", 16))[0].failed
    assert nights(row(0.79, "a", 16), row(0.0, "b", 0))[0].failed
    assert not nights(row(0.02, "a", 0), row(0.0, "b", 0))[0].failed


def test_small_drops_do_not_add_up_unseen():
    report, base = nights(row(1.0, "a"), row(0.96, "b", 19))
    assert not report.failed and len(report.changed) == 1
    assert base["GXXJ01/s"]["agreement"] == 0.96 and base["GXXJ01/s"]["best"] == 1.0
    assert judge([row(0.92, "c", 18)], base)[0].failed


@pytest.mark.parametrize("length", [40, 41, 170])
def test_a_line_said_twice_or_with_garbage_after_it_is_a_fall(length):
    report, _ = nights(row(1.0, "a", 20), row(1.0, "b", length))
    assert report.failed and "says more than its rows have" in markdown(report, "d")


def test_a_screen_that_reads_more_of_its_rows_is_no_fall():
    report, base = nights(row(0.5, "a", 10), row(1.0, "b", 22))
    assert not report.failed and base["GXXJ01/s"]["best"] == 1.0
    assert not nights(row(1.0, "a", 20), row(1.0, "b", 23))[0].failed       # a mark or two


def test_a_silent_screen_that_comes_to_read_its_rows_is_no_fall():
    """It says who speaks as well: that is the measure from then on, not the silence before."""
    silent, speaks = row(0.0, "a", 0), row(1.0, "b", 27)
    report, base = nights(silent, speaks)
    assert not report.failed and len(report.changed) == 1 and base["GXXJ01/s"]["added"] == 7
    assert not judge([speaks], base)[0].failed
    assert judge([row(1.0, "c", 40)], base)[0].failed                       # more again
    assert nights(silent, row(0.5, "b", 60))[0].failed                      # garbage, and half of the rows


def test_text_beyond_the_rows_does_not_creep_in_unseen():
    assert nights(row(1.0, "a", 20), row(1.0, "b", 23), row(1.0, "c", 26))[0].failed


def test_a_baseline_from_before_holds():
    """One written before `best` and `added` were kept."""
    old = {"GXXJ01/s": {"agreement": 1.0, "hash": "a", "length": 20}}
    assert not judge([row(1.0)], old)[0].failed and not judge([row(1.0)], old)[0].changed
    assert judge([row(0.9, "b", 18)], old)[0].failed and judge([row(1.0, "b", 40)], old)[0].failed


def test_accepted_it_is_the_new_best():
    report, base = nights(row(1.0, "a"), row(0.8, "b", 16), accept=("GXXJ01",))
    assert not report.failed and base["GXXJ01/s"]["best"] == 0.8
    assert not judge([row(0.8, "b", 16)], base)[0].failed


def test_a_screen_not_read_any_more_is_a_fall_until_accepted():
    _, base = judge([row(1.0), row(1.0, snap="t")], {})
    report, after = judge([row(1.0)], base)
    assert report.failed and report.lost == ["GXXJ01/t"] and after == base
    assert "- GXXJ01: 1 screens: t" in markdown(report, "d") and "1 bar screens aren't read any more: GXXJ01/t" in summary(report)
    report, after = judge([row(1.0)], base, ("GXXJ01",))
    assert not report.failed and list(after) == ["GXXJ01/s"]


def test_a_night_with_nothing_to_read_is_not_a_clean_one(tmp_path, capsys):
    (tmp_path / "regress").mkdir()
    (tmp_path / "regress/baseline.json").write_text('{"GXXJ01/s": {"agreement": 1.0, "hash": "a", "length": 20}}')
    with pytest.raises(NothingRead):
        regress(tmp_path, tmp_path, tmp_path, day="d")
    assert "GXXJ01/s" in json.loads((tmp_path / "regress/baseline.json").read_text())
    assert not (tmp_path / "regress/d.md").exists()
    assert cli.main(["regress", "--scratch", str(tmp_path), "--games", str(tmp_path), "--catalog", str(tmp_path)]) == 2
    assert "no bar screens to read" in capsys.readouterr().err


def test_the_inbox_starts_over_a_half_written_library_cache(tmp_path):
    (tmp_path / "library.json").write_text('{"ps1/a.chd": {"size": 1')
    assert Library(tmp_path, tmp_path / "library.json").known == {}
