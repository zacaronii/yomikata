"""`yomikata regress` over a bar screen whose entry says there is nothing to read on it: counted in one line, not
listed as read nothing, and named when its script does say something. The readings are made up."""
import json

from yomikata.regress import Report, Row, markdown, nothing_on

WHY = "no window is on the screen"


def row(snap, length, nothing="", error=None):
    return Row("GXXJ01", snap, None if error else 0.0, f"h{length}", length, error, nothing=nothing)


def test_it_is_counted_and_not_listed():
    report = Report(rows=[row("a", 0, WHY), row("b", 0)])
    told = markdown(report, "d")
    assert [r.snap for r in report.silent["GXXJ01"]] == ["b"]
    assert "1 screens of 1 games read nothing, and aren't checked. 1 more have nothing to read" in told
    assert "| GXXJ01 | 2 | 0 | 0 | 1 | 0 | 0 |" in told and WHY not in told
    assert "## Read nothing" not in markdown(Report(rows=[row("a", 0, WHY)]), "d")


def test_it_is_named_when_the_script_says_something_over_it():
    told = markdown(Report(rows=[row("a", 4, WHY)]), "d")
    assert f"## Read, though the entry says there is nothing to\n\n- GXXJ01 a: {WHY}" in told


def test_a_script_that_does_not_load_is_still_listed():
    assert "didn't run" in markdown(Report(rows=[row("a", 0, WHY, "didn't run")]), "d").split("## Read nothing")[1]


def test_what_an_entry_says(tmp_path):
    entry = tmp_path / "e.json"
    assert nothing_on(entry) == {}
    for regress, wanted in (("sequence", {}), ({"after_another": ["a", "b"]}, {}), ({"nothing_to_read": {"a": WHY}}, {"a": WHY})):
        entry.write_text(json.dumps({"regress": regress}), encoding="utf-8")
        assert nothing_on(entry) == wanted
