"""`yomikata regress` over an entry that asks for `after_another`: a script that takes the page already up when it
starts as said is ticked over another kept snap first, so that the screen's page comes as a new one. The scripts and
the lines are made up."""
import json
from pathlib import Path
from types import SimpleNamespace

import pytest

from yomikata import snapfile
from yomikata.reader import ReaderUnavailable, library_path

try:
    READER = library_path() is not None
except ReaderUnavailable:
    READER = False
pytestmark = pytest.mark.skipif(not READER, reason="the reader library isn't built")

GAME = "gc/Made Up (Japan).iso"
SKIPS = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
-- The line up when the script starts is taken as said; another is said once it has stood for five ticks.
local said, last, stood, fresh = nil, nil, 0, true
reader.on_frame(function()
    local line = mem.cstr(0x80000100, 32)
    if fresh then said, fresh = line, false end
    stood = line == last and stood + 1 or 0
    last = line
    if stood == 5 and line ~= said then
        said = line
        reader.emit{ text = text.sjis(line) }
    end
end)
"""
NEVER = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
-- The line is looked at once, when the script starts, and no other is ever noticed.
local seen = mem.cstr(0x80000100, 32)
reader.on_frame(function()
    if not seen then reader.emit{ text = "?" } end
end)
"""
LINES = {"bar-0": "りんご", "bar-1": "みかん", "bar-2": "ぶどう", "bar-3": "りんご"}     # bar-3 shows bar-0's page


@pytest.fixture
def world(tmp_path):
    catalog, scratch, games = tmp_path / "catalog", tmp_path / "scratch", tmp_path / "games"
    for folder in (catalog / "games" / "gc", scratch / "snaps", games / "gc"):
        folder.mkdir(parents=True)
    (games / GAME).write_bytes(b"")
    for name, line in LINES.items():
        memory = bytearray(0x1000)
        memory[0x100:0x100 + len(line.encode("shift_jis"))] = line.encode("shift_jis")
        snapfile.write(scratch / "snaps" / f"{name}.ram.gz", bytes(memory))
        (scratch / "snaps" / f"{name}.json").write_text(json.dumps(
            {"platform": "gc", "game": GAME, "base_address": "0x80000000", "frame": 1, "ocr": [line]},
            ensure_ascii=False), encoding="utf-8")

    def read(script, entry):
        from yomikata.regress import markdown, regress
        base = catalog / "games" / "gc" / "GXXJ01"
        Path(f"{base}.lua").write_text(script, encoding="utf-8")
        Path(f"{base}.json").write_text(json.dumps(entry), encoding="utf-8")
        report = regress(scratch, games, catalog, identify=lambda p: SimpleNamespace(platform="gc", id="GXXJ01"), day="d")
        return {r.snap: r for r in report.rows}, markdown(report, "d")
    return read


ASKS = {"regress": {"after_another": ["bar-0", "bar-1"]}}


def test_each_screen_is_read_after_the_named_snap_and_that_one_after_the_second(world):
    rows, told = world(SKIPS, ASKS)
    for name in ("bar-0", "bar-1", "bar-2"):
        assert (rows[name].agreement, rows[name].how) == (1.0, "after another"), rows[name]
    assert (rows["bar-0"].after, rows["bar-1"].after, rows["bar-2"].after) == ("bar-1", "bar-0", "bar-0")
    assert "- GXXJ01, after bar-1: 1 of 4 screens: bar-0\n" in told
    assert "- GXXJ01, after bar-0: 3 of 4 screens: bar-1, bar-2, bar-3\n" in told
    assert not any(line in told for line in LINES.values())


def test_the_same_page_as_the_snap_before_it_reads_nothing_and_is_named(world):
    rows, told = world(SKIPS, ASKS)
    assert rows["bar-3"].length == 0 and "1 of 4 screens: loads, and says nothing (bar-3)" in told


def test_a_script_that_never_notices_the_new_page_still_reads_nothing(world):
    rows, told = world(NEVER, ASKS)
    assert all(r.length == 0 and r.agreement == 0.0 for r in rows.values())
    assert "- GXXJ01: 4 of 4 screens: loads, and says nothing" in told


def test_an_entry_that_does_not_ask_is_read_still(world):
    rows, told = world(SKIPS, {})
    assert all(r.how == "still" and r.length == 0 and not r.after for r in rows.values())
    assert "Read after another" not in told


def test_a_named_snap_that_is_not_kept_is_told_and_nothing_else_stands_in_for_it(world):
    rows, told = world(SKIPS, {"regress": {"after_another": ["bar-0", "gone"]}})
    assert all(r.how == "still, another wanted" and r.length == 0 for r in rows.values())
    assert "- GXXJ01: 4 screens read still, as a snap the entry names to tick first isn't kept" in told
