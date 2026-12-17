"""`yomikata layout-check` on made-up snaps: Mother 2's script over memory made by its layout tests, with frames
drawn from invented glyph pictures, and the same frames drawn a pixel off. With YOMIKATA_SNAPS set to a folder of the
harness's snaps, also over Mother 2's kept session (mbl-*), the known-good case."""

import gzip
import hashlib
import json
import os
from pathlib import Path

import pytest

PIL = pytest.importorskip("PIL.Image")

from test_script_mother2_layout import Game  # noqa: E402

from yomikata import reader as rd  # noqa: E402
from yomikata.cli import main  # noqa: E402
from yomikata.layoutcheck import check  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/sfc/SHVC-MB.lua"


def glyph(char):
    """An invented picture for a character: 8 x 16, its ink from a hash, a column of ground on its right."""
    bits = hashlib.sha256(char.encode()).digest()
    return [[(bits[(y * 7 + x) % 32] >> (x % 8)) & 1 if 2 <= y < 14 and x < 7 else 0 for x in range(8)]
            for y in range(16)]


def snap(folder, name, frame, game, shift=0, down=0):
    """The game's memory as a snap, with a frame: its rows drawn where the window shows them, `shift` pixels right."""
    (folder / f"{name}.ram.gz").write_bytes(gzip.compress(bytes(game.ram)))
    (folder / f"{name}.json").write_text(json.dumps({"platform": "sfc", "base_address": "0x7E0000", "frame": frame}))
    image = PIL.new("RGB", (256, 224), (0, 0, 0))
    for row, words in enumerate(game.rows):
        for column, char in enumerate(words):
            if char == "　":
                continue
            for y, line in enumerate(glyph(char)):
                for x, ink in enumerate(line):
                    if ink:
                        image.putpixel((104 + 8 * column + x + shift, 15 + 16 * row + y + down), (255, 255, 255))
    image.save(folder / f"{name}.png")
    return folder / f"{name}.ram.gz"


def session(folder, shift=0):
    g, snaps, frame = Game(), [], 100
    for rows in [("◆はれた。",), ("◆はれた。", "◆はれ　あめ"), ("◆はれた。", "◆はれ　あめ", "◆あめ　はれ"),
                 ("◆はれ　あめ", "◆あめ　はれ"), ("◆はれ　あめ", "◆あめ　はれ", "◆た。")]:
        g.show(*rows)
        for _ in range(3):
            snaps.append(snap(folder, f"s-{len(snaps):02}", frame, g, shift))
            frame += 15
    return snaps


def test_boxes_that_line_up_are_counted_so(tmp_path):
    screens = check(SCRIPT, session(tmp_path), tmp_path / "out")
    shown = [s for s in screens if s.state == "layout"]
    assert shown and all(s.verdict().startswith("lines up") for s in shown)
    if rd.script_level() >= 2:                                             # a runtime that gives `earlier`
        assert sum(s.counts()["earlier"] for s in shown) > 0              # the rows said before still have boxes
    assert sum(s.counts()["lines up"] for s in shown) > sum(s.counts()["unsure"] for s in shown)
    table = (tmp_path / "out/table.md").read_text()
    assert table.splitlines()[2].startswith("| Screen |") and "はれ" not in table               # counts only, no game text
    assert (tmp_path / "out" / f"{shown[0].name}.png").is_file()


def test_boxes_half_a_cell_off_are_misses(tmp_path):
    # Off by less than the font leaves blank round its ink, a box still holds the whole picture: not a miss.
    assert all(s.verdict().startswith("lines up") for s in check(SCRIPT, session(tmp_path, shift=1)) if s.state == "layout")
    screens = check(SCRIPT, session(tmp_path, shift=4))
    assert all(s.verdict().endswith(("miss", "misses")) for s in screens if s.state == "layout" and s.counts()["boxes"] > 4)


def test_boxes_all_on_empty_ground_are_misses(tmp_path):
    # The window's rows drawn two rows lower than the script says: its boxes fall on ground, alike each time.
    g, snaps = Game(), []
    for n, rows in enumerate([("◆はれた。",), ("◆はれた。", "◆あめ"), ("◆ゆき", "◆はれた。")]):
        g.show(*rows)
        for k in range(2):
            snaps.append(snap(tmp_path, f"e-{n}{k}", 100 + 30 * n + 15 * k, g, down=64))
    shown = [s for s in check(SCRIPT, snaps) if s.counts()["boxes"]]
    assert shown and all(s.counts()["lines up"] == 0 and s.counts()["misses"] for s in shown)


def test_the_command_prints_the_table(tmp_path, capsys):
    snaps = session(tmp_path)
    assert main(["layout-check", str(SCRIPT), *map(str, snaps), "-o", str(tmp_path / "out")]) == 0
    out = capsys.readouterr().out.splitlines()
    assert out[0].startswith("Frames 256 × 224 (15); space 256 × 224") and out[-1].startswith("| **all 15**")


@pytest.mark.skipif(not os.environ.get("YOMIKATA_SNAPS"), reason="needs the harness's kept snaps (YOMIKATA_SNAPS)")
def test_mother_2_s_kept_session_lines_up():
    snaps = sorted(Path(os.environ["YOMIKATA_SNAPS"]).glob("mbl-*.ram.gz"))
    screens = check(SCRIPT, snaps)
    missed = {s.name for s in screens if s.counts()["misses"]}
    # Two screens are known to miss: the frame a page scrolls on, where memory is a frame ahead of the picture.
    assert missed <= {"mbl-r1-02", "mbl-y2-02"}
    shown = [s for s in screens if s.counts()["boxes"]]
    assert len(shown) > 400 and sum(s.counts()["earlier"] for s in shown) > 1000
