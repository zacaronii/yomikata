"""Shin Megami Tensei's table (games/sfc/SFC-56A9AAB6.tbl): the colon after a speaker's name (0x9A, among the codes
from which the font's frames and cursors begin) is text. An invented row."""

import os
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

from test_script_smt_logo import memory, write  # noqa: E402

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]


def test_the_colon_after_a_name_is_said():
    row = write(0x3DC4, [0x2000 | 0x2A, 0x2000 | 0x9A])             # か：
    table = (ROOT / "games/sfc/SFC-56A9AAB6.tbl").read_bytes()
    with rd.Reader(memory(row), platform="sfc", game_id="SFC-56A9AAB6", data={"tbl": table}) as r:
        r.load(bundle(ROOT / "games/sfc/SFC-56A9AAB6.lua"), "SFC-56A9AAB6.lua")
        said = []
        for frame in range(1, 5):
            r.frame(frame)
            said += [e["text"] for e in r.take("text")]
    assert said == ["か："]
