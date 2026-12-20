"""`yomikata layout-check` where some snaps have no frame beside them: their screens are skipped, said so in the table
with the boxes their layouts gave left unjudged, and the snaps that have frames are judged as ever. Mother 2's
script over memory made by its layout tests, frames from invented glyph pictures (test_layout_check.py)."""

from pathlib import Path

import pytest

PIL = pytest.importorskip("PIL.Image")

from test_layout_check import SCRIPT, session  # noqa: E402

from yomikata.layoutcheck import check, table  # noqa: E402


def test_a_snap_with_boxes_but_no_frame_is_skipped_and_said_so(tmp_path):
    snaps = session(tmp_path)
    whole = check(SCRIPT, snaps)
    dropped = [n for n, s in enumerate(whole) if s.state == "layout"][1::2]       # every other screen with boxes
    for n in dropped:
        Path(str(snaps[n]).replace(".ram.gz", ".png")).unlink()
    screens = check(SCRIPT, snaps, tmp_path / "out")
    for n, (before, after) in enumerate(zip(whole, screens)):
        if n in dropped:
            assert after.state == "no frame" and not after.boxes
            assert after.unjudged == before.counts()["boxes"] > 0
            assert after.verdict() == f"no frame, {after.unjudged} boxes not judged"
        else:
            assert after.state == before.state
            assert after.verdict().startswith("lines up") or after.state != "layout"
    text = table(screens)
    assert f"{len(dropped)} snaps have no frame beside them: " in text.splitlines()[0]
    assert f"{sum(screens[n].unjudged for n in dropped)} boxes their layouts gave are not judged" in text
    assert (tmp_path / "out/table.md").read_text() == text
    assert not (tmp_path / "out" / f"{screens[dropped[0]].name}.png").exists()
