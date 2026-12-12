"""`yomikata regress` over a screen with blind rows kept beside the rows it is held to: it falls by the old rows, is
named with its cause, and never counts as agreeing with blind rows. The script and the lines are made up."""
import json
from pathlib import Path
from types import SimpleNamespace

import pytest

from yomikata import snapfile
from yomikata.reader import ReaderUnavailable, library_path
from yomikata.regress import Report, Row, markdown

try:
    READER = library_path() is not None
except ReaderUnavailable:
    READER = False
needs_reader = pytest.mark.skipif(not READER, reason="the reader library isn't built")

GAME, TITLE = "gc/Made Up (Japan).iso", "## Blind rows show text the script doesn't say"
SCRIPT = """-- reader: title つくりもの (Made Up)
-- reader: no hooks
reader.on_frame(function()
    local bytes = mem.cstr(0x80000000 + OFFSET, 32)
    if bytes and #bytes > 0 and reader.changed("line", bytes) then reader.emit{ text = text.sjis(bytes) } end
end)
"""


@needs_reader
def test_it_is_held_to_its_old_rows_and_its_blind_rows_are_told(tmp_path):
    from yomikata.regress import regress
    catalog, scratch, games = tmp_path / "catalog", tmp_path / "scratch", tmp_path / "games"
    for folder in (catalog / "games" / "gc", scratch / "snaps", games / "gc"):
        folder.mkdir(parents=True)
    (games / GAME).write_bytes(b"")
    memory, line = bytearray(0x1000), "みかん"
    memory[0x100:0x100 + 6] = line.encode("shift_jis")
    for name, more in (("plain", {"ocr_source": "blind"}),
                       ("older", {"ocr_beside": {"rows": ["りんごがひとつ", "ぶどうがふたつ", line], "source": "blind",
                                                 "cause": "older lines still in the window"}})):
        snapfile.write(scratch / "snaps" / f"{name}.ram.gz", bytes(memory))
        (scratch / "snaps" / f"{name}.json").write_text(json.dumps(
            {"platform": "gc", "game": GAME, "base_address": "0x80000000", "frame": 1, "ocr": [line], **more},
            ensure_ascii=False), encoding="utf-8")
    script: Path = catalog / "games" / "gc" / "GXXJ01.lua"

    def run(offset):
        script.write_text(SCRIPT.replace("OFFSET", offset), encoding="utf-8")
        return regress(scratch, games, catalog, identify=lambda p: SimpleNamespace(platform="gc", id="GXXJ01"), day="d")
    first = run("0x100")
    rows, told = {r.snap: r for r in first.rows}, markdown(first, "d")
    assert not first.failed and rows["older"].agreement == 1.0 and rows["older"].beside < 0.8
    assert rows["plain"].beside is None
    assert "| GXXJ01 | 2 | 1 | 1 | 0 | 0 | 0 |" in told                  # one blind, the other unchanged only
    assert "- GXXJ01: 1 of 2 screens (older lines still in the window 1)" in told
    assert not any(word in told for word in ("みかん", "りんご", "ぶどう"))
    assert {r.snap for r, _ in run("0x200").fell} == {"plain", "older"}   # a later fall still shows


def test_each_game_is_told_with_its_causes_and_what_came_to_agree():
    def row(gid, snap, beside, cause):
        return Row(gid, snap, 1.0, "h", 5, beside=beside, cause=cause)
    told = markdown(Report(rows=[row("A", "0", 0.5, "marks only"), row("A", "1", 0.5, "not known"),
                                 row("A", "2", 0.1, "not known"), row("B", "0", 0.9, "not known"),
                                 Row("C", "0", 1.0, "h", 5)]), "d").split(TITLE)[1]
    assert "- A: 3 of 3 screens (marks only 1, not known 2)" in told
    assert "- B: 1 screens now agree with their blind rows" in told and "- B: 0" not in told and "- C" not in told


def test_without_any_there_is_no_such_section():
    assert TITLE not in markdown(Report(rows=[Row("C", "0", 1.0, "h", 5)]), "d")
