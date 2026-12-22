"""lib/konami_pen.lua: where each character of a page lands, walked again from the renderer's codes. Invented
codes only: 0x9100 and up stand for any kana or kanji."""

import json
import os
import tempfile
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
HASH, OPEN, CLOSE, COMMA, R, N, NEWLINE = 0x8023, 0x807B, 0x807D, 0x9002, 0x8052, 0x804E, 0x800A
HANG = 0x4000                            # on a character that may not begin a row
AT = {"x": 78, "y": 169, "step": 12, "high": 12, "pitch": 20, "per": 17, "rows": 3}


def places(codes, **at):
    """konami_pen.places for `codes`, as a list of [x, y, w, h], or None."""
    source = ('local pen = require("lib.konami_pen")\n'
              'function walk(codes, at) local p = pen.places(codes, at) if not p then return "nil" end\n'
              '  local out = {} for _, one in ipairs(p) do out[#out + 1] = table.concat(one, ",") end\n'
              '  return table.concat(out, ";") end')
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "t.lua"
        path.write_text(source, encoding="utf-8")
        text = bundle(path, ROOT)
    where = {**AT, **at}
    lua_codes = "{" + ",".join(str(c) for c in codes) + "}"
    lua_at = "{" + ",".join(f"{k}={v}" for k, v in where.items()) + "}"
    with rd.Reader(lambda address, size: b"", platform="ps1") as r:
        r.load(text)
        out = r.eval(f"walk({lua_codes}, {lua_at})")
    if out == "nil":
        return None
    return [json.loads(f"[{one}]") for one in out.split(";")] if out else []


def kana(n, start=0x9100):
    return [start + k for k in range(n)]


def test_each_character_takes_a_cell():
    assert places(kana(3)) == [[78, 169, 12, 12], [90, 169, 12, 12], [102, 169, 12, 12]]
    assert places(kana(2), x=10, y=20, step=16, high=14) == [[10, 20, 16, 14], [26, 20, 16, 14]]


def test_a_full_row_goes_on_below_and_a_character_that_may_not_begin_a_row_hangs_on():
    full = places(kana(18))
    assert full[16] == [78 + 12 * 16, 169, 12, 12] and full[17] == [78, 189, 12, 12]
    hung = places(kana(17) + [COMMA | HANG] + kana(1))
    assert hung[17] == [78 + 12 * 17, 169, 12, 12] and hung[18] == [78, 189, 12, 12]
    # Only one cell hangs: a second one begins the next row.
    two = places(kana(17) + [COMMA | HANG, 0x9003 | HANG])
    assert two[17][1] == 169 and two[18] == [78, 189, 12, 12]


def test_a_reading_takes_no_cell():
    word = [HASH, OPEN, 0x9200, 0x9201, COMMA] + kana(5, 0x9300) + [CLOSE, HASH]
    assert places(kana(1) + word + kana(1)) == [[78, 169, 12, 12], [90, 169, 12, 12], [102, 169, 12, 12],
                                                [114, 169, 12, 12]]
    lettered = [HASH, R, OPEN, 0x9200, COMMA, 0x9300, CLOSE]           # "#R{", no "#" after
    assert places(lettered + kana(1)) == [[78, 169, 12, 12], [90, 169, 12, 12]]
    plain = [HASH, OPEN, 0x9200, 0x9201, CLOSE]                         # a group with no reading
    assert len(places(plain)) == 2


def test_new_rows():
    assert places(kana(1) + [HASH, N] + kana(1) + [NEWLINE] + kana(1)) == [
        [78, 169, 12, 12], [78, 189, 12, 12], [78, 209, 12, 12]]


def test_what_the_walk_does_not_know_gives_nothing():
    assert places(kana(2) + [0x8041]) is None                          # an ASCII letter, drawn narrower
    assert places(kana(2) + [0x9009]) is None                          # a code the measuring pass treats apart
    assert places(kana(2) + [0x9001]) is None                          # the wide space
    assert places([HASH, 0x802D] + kana(1)) is None                    # the long dash
    assert places([HASH, 0x8054] + kana(1)) is None                    # another command
    assert places([HASH, OPEN, 0x9200, COMMA, 0x9300]) is None         # a group not closed on the page
    assert places(kana(17 * 3 + 1)) is None                            # more rows than the window has
    assert places(kana(17 * 3)) is not None
