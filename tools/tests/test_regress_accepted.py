"""The nightly check's reviewed lines for a screen that reads worse on purpose, and rows read anew under the same text.
Numbers and made-up names only."""

import json
from pathlib import Path

import pytest
from jsonschema import Draft202012Validator

from yomikata.regress import Row, accepted_on, asked, judge, markdown, nothing_on

SCHEMA = Path(__file__).resolve().parents[2] / "schema" / "entry.schema.json"


def row(agreement, hash="a", length=20, snap="s", rows=20, **more):
    return Row("GXXJ01", snap, agreement, hash, length, rows=rows, **more)


def judged(now, *before, base=None):
    base = dict(base or {})
    for r in before:
        _, base = judge([r], base)
    return judge([now], base)


LINE = (1.0, 1.0, 6, "says who speaks")


def test_a_reviewed_line_takes_its_fall_once_and_says_why():
    now = row(1.0, "b", 26, accepted=LINE)
    report, base = judged(now, row(1.0))
    assert not report.failed and [r.snap for r, _ in report.accepted] == ["s"]
    text = markdown(report, "d")
    assert "1 worse as accepted" in text and "GXXJ01 s: 1.0 -> 1.00 (says who speaks), text changed" in text
    again, _ = judge([now], base)
    assert not again.failed and not again.accepted and not again.changed


@pytest.mark.parametrize("now", [row(1.0, "b", 40, accepted=LINE),           # more than its line says
                                 row(0.8, "b", 20, accepted=LINE),           # agrees less than its line says
                                 row(None, "b", 0, accepted=LINE),           # doesn't load
                                 row(1.0, "b", 26)])                         # no line
def test_anything_else_is_still_a_fall(now):
    assert judged(now, row(1.0))[0].failed


def test_a_line_for_another_best_accepts_nothing():
    assert judged(row(0.7, "b", 14, accepted=(0.85, 0.7, 0, "why")), row(1.0))[0].failed
    assert not judged(row(0.7, "b", 14, accepted=(1.0, 0.7, 0, "why")), row(1.0))[0].failed


def test_worse_than_accepted_later_is_a_fall():
    _, base = judged(row(1.0, "b", 26, accepted=LINE), row(1.0))
    assert judge([row(0.8, "c", 22, accepted=LINE)], base)[0].failed
    assert judge([row(1.0, "c", 46, accepted=LINE)], base)[0].failed


def test_the_fall_names_the_number_a_line_needs():
    assert "(says more than its rows have; 6 characters beyond its rows)" in markdown(judged(row(1.0, "b", 26), row(1.0))[0], "d")


def test_the_same_text_held_to_other_rows_is_no_fall():
    report, base = judged(row(0.7, "a", held="2"), row(1.0, "a", held="1"))
    assert not report.failed and "0.70, the same text held to other rows" in markdown(report, "d")
    assert base["GXXJ01/s"]["best"] == 0.7
    assert judge([row(0.6, "b", held="2")], base)[0].failed                  # and it can fall from there


def test_other_rows_and_another_text_can_be_a_fall():
    assert judged(row(0.7, "b", held="2"), row(1.0, "a", held="1"))[0].failed


def test_new_rows_and_a_worse_reading_on_one_night_do_not_hide_each_other():
    # It agrees with the new rows as it did with the old ones; with the old ones it has fallen.
    before = row(0.85, "a", held="1")
    report, base = judged(row(0.85, "b", held="2", was=(0.7, 20)), before)
    assert report.failed and "0.85 -> 0.70 (agrees less" in markdown(report, "d") and base["GXXJ01/s"]["held"] == "1"
    # And a text no worse by the old rows isn't a fall for agreeing less with the new.
    report, base = judged(row(0.7, "b", held="2", was=(0.85, 20)), before)
    assert not report.failed and base["GXXJ01/s"]["best"] == 0.7


def test_the_rows_of_a_baseline_are_kept_beside_it(tmp_path, monkeypatch):
    from yomikata import regress as module
    nights = iter([[row(1.0, "a", held="1", ocr=["x"])],
                   [row(0.5, "b", held="2", ocr=["y"], was=(0.5, 20))],          # falls: its old rows stay
                   [row(1.0, "a", held="2", ocr=["y"], was=(1.0, 20))]])         # the old text again: the new ones hold
    monkeypatch.setattr(module, "keep", lambda *a: (0, {}))
    monkeypatch.setattr(module, "reread", lambda *a: next(nights))
    (tmp_path / "regress").mkdir()
    for expected in (["x"], ["x"], ["y"]):
        module.regress(tmp_path, tmp_path, tmp_path, day="d")
        assert json.loads((tmp_path / "regress/held.json").read_text())["GXXJ01/s"] == expected


def test_the_same_text_and_rows_keep_their_best():
    _, base = judged(row(0.96, "b", held="1"), row(1.0, "a", held="1"))
    _, base = judge([row(0.96, "b", held="1")], base)
    assert base["GXXJ01/s"]["best"] == 1.0


def test_a_baseline_from_before_rows_were_hashed():
    old = {"GXXJ01/s": {"agreement": 1.0, "hash": "a", "length": 20}, "GXXJ01/gone": {"agreement": 1.0, "hash": "c", "length": 9}}
    report, base = judge([row(0.7, "a", held="2")], old)
    assert not report.failed and report.dropped == ["GXXJ01/gone"] and list(base) == ["GXXJ01/s"]
    assert "1 screens of the baseline were gone before" in markdown(report, "d")
    assert judge([row(0.7, "b", held="2")], old)[0].failed


def test_what_an_entry_asks(tmp_path):
    entry = tmp_path / "GXXJ01.json"
    asks = {"sequence": True, "accepted": [{"why": "says who speaks", "screens": {"s": [1.0, 1.0, 6]}}]}
    entry.write_text(json.dumps({"regress": asks}), encoding="utf-8")
    assert asked(entry) == (True, []) and accepted_on(entry) == {"s": LINE} and nothing_on(entry) == {}
    entry.write_text('{"regress": "sequence"}', encoding="utf-8")
    assert asked(entry) == (True, []) and accepted_on(entry) == {}
    schema = json.loads(SCHEMA.read_text(encoding="utf-8"))["properties"]["regress"]
    right = Draft202012Validator({"anyOf": schema["anyOf"]}).is_valid
    assert right(asks) and right("sequence")
    assert not right({"accepted": [{"screens": {"s": [1.0, 1.0, 6]}}]})      # no why
    assert not right({"accepted": [{"why": "a", "screens": {"s": [1.0]}}]})
