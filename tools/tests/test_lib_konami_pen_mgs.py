"""lib/konami_pen.lua's proportional walk (Metal Gear Solid's renderer): where each code of a line lands, the widest
row and the last row. Invented codes and widths only: 0x9100 and up stand for any kana or kanji, and the table
gives every ASCII character width 6 but those set below."""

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
HASH, OPEN, CLOSE, COMMA, N, BAR, NEWLINE = 0x8023, 0x807B, 0x807D, 0x9002, 0x804E, 0x807C, 0x800A
A, I, BANG, SPACE = 0x8041, 0x8049, 0x8021, 0x8020
WIDTHS = {I - 0x8020: 3, BANG - 0x8020: 4}   # by the table's index: the character less 0x20


def walk(codes, spacing=0, limit=200, fixed=False, widths=None):
    """konami_pen.proportional for `codes`: (places by index, widest, last row), or None."""
    table = {**WIDTHS, **(widths or {})}
    source = ('local pen = require("lib.konami_pen")\n'
              'function walk(codes, at, widths)\n'
              '  at.width = function(i) return widths[i] or (i >= 0 and i < 0x60 and 6 or 0) end\n'
              '  local p, widest, last = pen.proportional(codes, at)\n'
              '  if not p then return "nil" end\n'
              '  local out = {}\n'
              '  for i = 1, #codes do local one = p[i]\n'
              '    out[i] = type(one) == "table" and table.concat(one, ",") or tostring(one) end\n'
              '  return table.concat(out, ";") .. "|" .. widest .. "|" .. last end')
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "t.lua"
        path.write_text(source, encoding="utf-8")
        text = bundle(path, ROOT)
    lua_codes = "{" + ",".join(str(c) for c in codes) + "}"
    lua_at = f"{{spacing={spacing},limit={limit},fixed={'true' if fixed else 'false'}}}"
    lua_table = "{" + ",".join(f"[{k}]={v}" for k, v in table.items()) + "}"
    with rd.Reader(lambda address, size: b"", platform="ps1") as r:
        r.load(text)
        out = r.eval(f"walk({lua_codes}, {lua_at}, {lua_table})")
    if out == "nil":
        return None
    places, widest, last = out.split("|")
    parsed = []
    for one in places.split(";") if places else []:
        parsed.append([int(v) for v in one.split(",")] if "," in one else (None if one == "nil" else one))
    return parsed, int(widest), int(last)


def test_kana_step_twelve_and_ascii_its_own_width_each_plus_the_spacing():
    places, widest, last = walk([0x9100, A, I, 0x9101], spacing=2)
    assert places == [[0, 0, 14], [14, 0, 8], [22, 0, 5], [27, 0, 14]]
    assert (widest, last) == (41, 0)


def test_a_bang_takes_more_room_unless_another_follows():
    assert walk([BANG, 0x9100])[0][0] == [0, 0, 12]           # 4 and 8 more
    assert walk([BANG, BANG])[0] == [[0, 0, 4], [4, 0, 12]]    # the last of them only
    assert walk([BANG, 0x8029])[0][0] == [0, 0, 6]            # 2 more before a bracket


def test_new_rows_and_a_reading_that_takes_no_room():
    places, widest, last = walk([0x9100, BAR, 0x9101, HASH, N, HASH, OPEN, 0x9102, 0x9103, COMMA, 0x9104, CLOSE,
                                 HASH, 0x9105])
    assert places == [[0, 0, 12], "row", [0, 1, 12], "row", None, None, None, [0, 2, 12], [12, 2, 12], None,
                      None, None, None, [24, 2, 12]]
    assert (widest, last) == (36, 2)
    assert walk([0x9100, NEWLINE, 0x9101])[0][1] == "row"


def test_a_row_ends_where_the_next_character_would_reach_the_limit():
    # The limit is 12 less unless the window's flag says so: 60 - 12 = 48 fits four cells, 60 five.
    places, widest, last = walk([0x9100 + k for k in range(5)], limit=60)
    assert [p[:2] for p in places] == [[0, 0], [12, 0], [24, 0], [36, 0], [0, 1]]
    assert (widest, last) == (48, 1)
    places, widest, last = walk([0x9100 + k for k in range(6)], limit=60, fixed=True)
    assert [p[:2] for p in places[4:]] == [[48, 0], [0, 1]] and (widest, last) == (60, 1)


def test_lines_the_walk_does_not_know_give_nil():
    assert walk([0x9100, HASH, 0x802D]) is None                # the long dash
    assert walk([0x9100, 0x800C, 0x8001]) is None             # a colour
    assert walk([0x9100, A], widths={A - 0x8020: 0}) is None  # a character of no width
    assert walk([HASH, OPEN, 0x9100, COMMA, 0x9101]) is None   # a reading not closed
    assert walk([0x9100 + k for k in range(4)] + [0xD100], limit=60) is None   # a hanging character at a wrap


def test_a_space_is_a_place_too():
    assert walk([A, SPACE, A])[0] == [[0, 0, 6], [6, 0, 6], [12, 0, 6]]


def test_a_new_row_right_after_a_row_ended_by_itself_is_that_row():
    places, _, last = walk([0x9100 + k for k in range(4)] + [BAR, 0x9104, BAR, 0x9105], limit=60)
    assert places[3][:2] == [36, 0] and places[4] == "row" and places[5][:2] == [0, 1]
    assert places[6] == "row" and places[7][:2] == [0, 2] and last == 2
