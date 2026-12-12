"""Rows read blind: numbered sheets with the key apart, their readings given back, a bar met by no others, each
difference told by its characters, and the nightly check that calls nothing correct on other rows."""
import json

import pytest

from test_harness import SCRIPT, needs_reader, session  # noqa: F401  (session is a fixture)
from yomikata.harness.session import HarnessError
from yomikata.rowdiff import difference


def meta(tmp_path, name):
    return json.loads((tmp_path / f"scratch/snaps/{name}.json").read_text(encoding="utf-8"))


def snaps(s, *names):
    for name in names:
        s.run(3)
        s.snap(name)


def test_the_sheets_name_no_snap_and_the_key_is_kept_apart(session, tmp_path, monkeypatch):  # noqa: F811
    monkeypatch.setattr("yomikata.harness.session.BLIND_SHEET", 2)
    snaps(session, "hidden-a", "hidden-b", "hidden-c")
    out = session.sheet(["hidden-a", "hidden-b", "hidden-c"], blind="one")
    assert (out["screens"], out["sheets"]) == (3, 2) and "hidden" not in json.dumps(out)
    folder = tmp_path / "scratch/blind/one"
    assert sorted(p.name for p in folder.iterdir()) == ["sheet-01.png", "sheet-02.png"]
    assert not any(b"hidden" in p.read_bytes() for p in folder.iterdir())
    key = json.loads((tmp_path / "scratch/blind-keys/one.json").read_text(encoding="utf-8"))
    assert {n: k["snap"] for n, k in key.items()} == {"1": "hidden-a", "2": "hidden-b", "3": "hidden-c"}
    assert session.sheet(blind="one", number=2) == ("image", (folder / "sheet-02.png").read_bytes())
    for bad in (lambda: session.sheet(["hidden-a"], blind="one"), lambda: session.sheet(blind="two"), lambda: session.sheet(),
                lambda: session.sheet(["nothing"], blind="two"), lambda: session.sheet(blind="one", number=3),
                lambda: session.sheet(["hidden-a"], blind="two", number=5)):
        with pytest.raises(HarnessError):
            bad()
    assert not (tmp_path / "scratch/blind/two").exists()


def test_the_readings_go_to_their_snaps_with_where_they_come_from(session, tmp_path):  # noqa: F811
    snaps(session, "a", "b", "c")
    session.sheet(["a", "b", "c"], blind="one")
    read = {"1": ["こんにちは", ""], "2": False, "3": {"lines": ["今日は"], "ruby": [["今日", "きょう"]]}}
    out = session.snap_lines(blind="one", readings=read, reader="a fresh session, the sheets only")
    assert out == {"set": "one", "snaps": 3, "with_text": 2, "no_text": 1, "source": "blind"}
    assert meta(tmp_path, "a")["ocr"] == ["こんにちは"] and meta(tmp_path, "b")["no_text"] is True
    assert meta(tmp_path, "c")["ruby_seen"] == [["今日", "きょう"]]
    assert all(meta(tmp_path, n)["ocr_source"] == "blind" and meta(tmp_path, n)["ocr_set"] == "one" for n in "abc")
    # Corrected by hand, they are typed rows again.
    session.snap_lines("a", ocr=["こんばんは"])
    assert meta(tmp_path, "a")["ocr_source"] == "typed" and "ocr_reader" not in meta(tmp_path, "a")
    # The same from the file the reader left beside the sheets.
    (tmp_path / "scratch/blind/one/readings.json").write_text(json.dumps(read), encoding="utf-8")
    session.snap_lines(blind="one", reader="a fresh session")
    assert meta(tmp_path, "a")["ocr"] == ["こんにちは"] and meta(tmp_path, "a")["ocr_source"] == "blind"


def test_readings_short_of_a_number_or_of_another_picture_are_refused_whole(session, tmp_path):  # noqa: F811
    snaps(session, "a", "b")
    session.sheet(["a", "b"], blind="one")
    whole = {"1": ["x"], "2": ["y"]}
    for bad, why in (({"readings": {"1": ["x"]}, "reader": "r"}, "1 of 2 missing"),
                     ({"readings": {**whole, "3": ["z"]}, "reader": "r"}, "1 not in the set"),
                     ({"readings": {"1": ["x"], "2": "y"}, "reader": "r"}, "list of lines"),
                     ({"readings": whole}, "who read"), ({"readings": whole, "reader": "r", "name": "a"}, "alone"),
                     ({"reader": "r"}, "couldn't be read")):
        with pytest.raises(HarnessError, match=why):
            session.snap_lines(blind="one", **bad)
    with pytest.raises(HarnessError, match="go with blind"):
        session.snap_lines("a", ocr=["x"], reader="r")
    session.run(5)
    session.snap("b")                                               # taken again: another picture than the one read
    with pytest.raises(HarnessError, match="changed since"):
        session.snap_lines(blind="one", readings=whole, reader="r")
    assert meta(tmp_path, "a")["ocr"] == []                         # nothing of any of them was written


@needs_reader
def test_a_bar_is_met_by_blind_rows_alone(session, tmp_path):  # noqa: F811
    """Thirty screens that agree over three scenes: short of the bar while their rows are typed, met once they are
    read blind, and short again when one of them is typed over."""
    names = [f"bar-{i:02d}" for i in range(30)]
    assert session.script_try(SCRIPT)["loaded"]
    snaps(session, *names)
    for name in names:                                              # what was said on the way, the same at each
        path = tmp_path / f"scratch/snaps/{name}.json"
        path.write_text(json.dumps({**meta(tmp_path, name), "said": [{"text": "こんにちは"}]}), encoding="utf-8")
    scenes = {"one": names[:10], "two": names[10:20], "three": names[20:]}
    session.snap_lines(screens={n: ["こんにちは"] for n in names})
    typed = session.compare(SCRIPT, scenes=scenes, live=True)
    assert not typed["bar"]["met"] and typed["rows_read"] == {"typed": 30}
    assert len(typed["bar"]["short_of_it"]) == 1 and "30 of 30 screens weren't read blind" in typed["bar"]["short_of_it"][0]
    session.sheet(names, blind="one")
    session.snap_lines(blind="one", readings={str(i + 1): ["こんにちは"] for i in range(30)}, reader="a fresh session")
    blind = session.compare(SCRIPT, scenes=scenes, live=True)
    assert blind["bar"]["met"], blind["bar"]["short_of_it"]
    assert blind["rows_read"] == {"blind": 30} and blind["text"]["the same"] == 30 and blind["differs"] == []
    session.snap_lines("bar-07", ocr=["こんにちは"])
    again = session.compare(SCRIPT, scenes=scenes, live=True)
    assert not again["bar"]["met"] and "1 of 30" in again["bar"]["short_of_it"][0]


@needs_reader
def test_compare_lists_a_wrong_character_a_mark_and_a_missing_line(session):  # noqa: F811
    """Each of these passes the 80% or nearly: the counts and the list tell them apart."""
    session.steps([{"wait": 1, "snap": True}, {"wait": 10, "snap": True}, {"wait": 10, "snap": True}], prefix="c")
    session.snap_lines(screens={"c-000": ["こんにちわ"], "c-001": ["さようなら！"], "c-002": ["またあした", "ね"]})
    out = session.compare(SCRIPT)
    assert out["script"]["of those, agreeing 80% or more"] == 3
    assert out["text"] == {"screens with text": 3, "the same": 0, "only punctuation differs": 1, "a character wrong": 1,
                           "said less than the rows": 1, "said more than the rows": 0}
    assert out["differs"] == [{"snap": "c-000", "kinds": ["wrong"], "changed": [["わ", "は"]]},
                              {"snap": "c-001", "kinds": ["punctuation"], "punctuation": [["!", ""]]},
                              {"snap": "c-002", "kinds": ["less"], "missing": ["ね"]}]


@pytest.mark.parametrize("said, seen, kinds, rest", [
    ([("", "そら　だ")], ["そら", "だ"], ["same"], {}),                             # spaces and rows aside
    ([("", "ＡＢ１")], ["AB1"], ["same"], {}),                                     # and width
    ([("ミカ", "そらだ")], ["ミカ", "そらだ"], ["same"], {}),
    ([("ミカ", "そらだ")], ["そらだ"], ["same"], {}),                               # rows without the name
    ([("", "そらだ")], ["ミカ", "そらだ"], ["less"], {"missing": ["ミカ"]}),          # a name not said
    ([("", "そら…だ")], ["そら……だ"], ["punctuation"], {"punctuation": [["...", ""]]}),
    ([("", "実は")], ["……実は"], ["punctuation"], {"punctuation": [["......", ""]]}),
    ([("", "へや")], ["ヘや"], ["wrong"], {"changed": [["ヘ", "へ"]]}),              # katakana read as hiragana
    ([("", "そら�")], ["そら空"], ["wrong"], {"changed": [["空", "�"]]}),
    ([("", "そら�")], ["そら！"], ["more"], {"extra": ["�"]}),            # an unread character isn't a mark
    ([("", "そら"), ("", "そら")], ["そら"], ["more"], {"extra": ["そら"]}),         # said twice
    ([], ["そら"], ["less"], {"missing": ["そら"]}),
])
def test_what_differs(said, seen, kinds, rest):
    assert difference(said, seen) == {"kinds": kinds, **rest}


def test_the_nightly_report_calls_only_blind_rows_agreeing():
    from yomikata.regress import Report, Row, markdown
    row = lambda snap, source: Row("GXXJ01", snap, 1.0, "h", 5, None, "still", source)               # noqa: E731
    rows = [row("a", "blind"), row("b", "typed"), row("c", "copied"), row("d", "unknown")]
    told = markdown(Report(rows=rows, changed=[(rows[1], {"agreement": 1.0, "hash": "g"})]), "d")
    assert "| GXXJ01 | 4 | 1 | 2 | 0 | 1 | 0 |" in told and "not that it is correct" in told
    assert Row("GXXJ01", "e", 1.0, "h", 5).source == "unknown"
