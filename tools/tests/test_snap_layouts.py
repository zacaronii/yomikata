"""A snap keeps the layouts the script has open as it is taken (its .json's `layouts`, each with the text it boxes),
and `yomikata layout-check --live` judges those against the snap's picture without running the script again: for a
script that reads what is typed, which snaps of the moments after can't make say it again. Invented text."""

import json
from pathlib import Path

import pytest

PIL = pytest.importorskip("PIL.Image")

from test_harness import needs_reader, session  # noqa: E402,F401
from test_layout_check import SCRIPT as MOTHER2, session as mother2_snaps  # noqa: E402

from yomikata.layoutcheck import check, table  # noqa: E402

LAYOUTS = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
local n = 0
reader.on_frame(function()
    n = n + 1
    if n == 2 then
        reader.emit{ text = "あい", window = "message" }
        reader.layout("message", { space = { 64, 48 }, box = { 4, 30, 24, 12 },
                                   glyphs = { { 4, 30, 12, 12 }, { 16, 30, 12, 12 } } })
    elseif n == 3 then
        reader.emit{ text = "か", window = "name" }
        reader.layout("name", { space = { 64, 48 }, glyphs = { { 4, 4, 12, 12 } } })
    elseif n == 5 then
        reader.layout("name", nil)
    elseif n == 7 then
        reader.emit{ text = "う", window = "message" }    -- a new page in the window: the old boxes go with it
    end
end)
"""


@needs_reader
def test_a_snap_keeps_the_layouts_open_as_it_is_taken(session):  # noqa: F811
    assert session.script_try(LAYOUTS)["loaded"]
    folder = session.roots.scratch / "snaps"
    kept = {}
    for frames, name in [(1, "none"), (1, "one"), (1, "two"), (2, "closed"), (2, "said")]:
        session.run(frames)
        session.snap(f"l-{name}")
        kept[name] = json.loads((folder / f"l-{name}.json").read_text(encoding="utf-8"))["layouts"]
    message = {"window": "message", "text": "あい", "space": [64, 48], "box": [4, 30, 24, 12],
               "glyphs": [[4, 30, 12, 12], [16, 30, 12, 12]]}
    assert kept["none"] == []
    assert kept["one"] == [message]
    assert kept["two"] == [message, {"window": "name", "text": "か", "space": [64, 48], "glyphs": [[4, 4, 12, 12]]}]
    assert kept["closed"] == [message]
    assert kept["said"] == []


def test_a_snap_taken_with_no_script_keeps_no_layouts(session):  # noqa: F811
    session.snap("l-bare")
    meta = json.loads((session.roots.scratch / "snaps/l-bare.json").read_text(encoding="utf-8"))
    assert "layouts" not in meta


def recorded_from(screens, snaps):
    """Each snap's .json given the layouts the script had open on it, as the harness keeps them: rebuilt from what
    layout-check found running the script over the snaps (the boxes' characters and places, by page)."""
    for screen, path in zip(screens, snaps):
        meta_path = path.with_name(path.name.split(".")[0] + ".json")
        meta = json.loads(meta_path.read_text())
        layouts = []
        if screen.state == "layout":
            page = [b for b in screen.boxes if not b.earlier]
            earlier = [b for b in screen.boxes if b.earlier]
            layouts.append({"window": "message", "text": "".join(b.char for b in page), "space": list(screen.space),
                            "box": list(screen.window_box) if screen.window_box else None,
                            "glyphs": [list(b.rect) for b in page],
                            **({"earlier": [{"text": "".join(b.char for b in earlier),
                                             "glyphs": [list(b.rect) for b in earlier]}]} if earlier else {})})
        meta["layouts"] = layouts
        meta_path.write_text(json.dumps(meta, ensure_ascii=False))


def test_live_judges_the_kept_layouts_as_running_the_script_does(tmp_path):
    snaps = mother2_snaps(tmp_path)
    ran = check(MOTHER2, snaps)
    recorded_from(ran, snaps)
    live = check(MOTHER2, snaps, tmp_path / "out", live=True)
    assert [s.counts() for s in live] == [s.counts() for s in ran]
    assert [s.verdict() for s in live] == [s.verdict() for s in ran]
    assert any(s.state == "layout" for s in live)
    assert "はれ" not in (tmp_path / "out/table.md").read_text()


def test_live_with_no_layouts_two_windows_and_none_recorded(tmp_path):
    snaps = mother2_snaps(tmp_path)
    ran = check(MOTHER2, snaps)
    recorded_from(ran, snaps)
    first = next(n for n, s in enumerate(ran) if s.state == "layout")
    shown = json.loads(snaps[first].with_name(snaps[first].name.split(".")[0] + ".json").read_text())["layouts"][0]

    def put(n, layouts):
        path = snaps[n].with_name(snaps[n].name.split(".")[0] + ".json")
        meta = json.loads(path.read_text())
        if layouts is None:
            meta.pop("layouts")
        else:
            meta["layouts"] = layouts
        path.write_text(json.dumps(meta, ensure_ascii=False))
    put(first, [shown, {**shown, "window": "other", "earlier": []}])   # the same boxes again, in a second window
    put(first + 1, [])                                                 # the script had nothing open
    put(first + 2, None)                                               # a harness from before kept none
    live = check(MOTHER2, snaps, live=True)
    assert live[first].counts()["boxes"] == 2 * len(shown["glyphs"]) + len(shown.get("earlier", [{}])[0].get("glyphs", []))
    assert live[first].verdict().startswith("lines up")
    assert live[first + 1].state == "closed" and not live[first + 1].boxes
    assert live[first + 2].state == "not recorded" and live[first + 2].verdict() == "not recorded"
    assert "not recorded" in table(live)
    Path(str(snaps[first + 2]).replace(".ram.gz", ".png")).unlink()
    assert check(MOTHER2, snaps, live=True)[first + 2].state == "no frame"
