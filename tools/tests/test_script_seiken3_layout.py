"""Where Seiken Densetsu 3's script says its page is drawn: the window's band from the game's HDMA table, each cell
from the map. Invented pictures for invented lines, as in test_script_seiken3.py."""

import struct
from pathlib import Path

from test_script_seiken3 import DICTIONARY, page

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
BAND, LINES = 0x7FE710, 0x7FE880


def banded(moment, first, lines, down, across=0):
    """A moment with the window's band: `first` and `lines` of the picture, the layer scrolled by `across`, `down`."""
    read, vram = moment
    table = bytes([first, 0x60, 0xE7, 0x80 | lines, 0x80, 0xE8, 1, 0x60, 0xE7, 0]) + bytes(20)
    data = struct.pack("<hh", across, down) * lines

    def with_band(address, size):
        if BAND <= address < BAND + len(table):
            return table[address - BAND:address - BAND + size]
        if LINES <= address < LINES + len(data):
            return data[address - LINES:address - LINES + size]
        return read(address, size)
    return with_band, vram


def run(moments, picture=None, loaded_at=None, switch=None):
    with rd.Reader(moments[0][0], platform="sfc", game_id="SHVC-A3DJ", regions={"vram": moments[0][1]},
                   data={"glyphs": DICTIONARY}) as r:
        if picture:
            r.picture(*picture)
        r.load(bundle(ROOT / "games/sfc/SHVC-A3DJ.lua"), "SHVC-A3DJ.lua")
        events = []
        for frame, (read, vram) in enumerate(moments, 1):
            if frame == loaded_at:
                r.state_loaded()
            if switch and frame == switch[0]:
                r.picture(*switch[1])
            r.read = read
            r.regions["vram"] = vram
            r.frame(frame)
            events += r.take()
    return [e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def cells(rows, top, scale=1):
    """The boxes of rows of `rows` characters, the first row's top at `top`, a line break between rows."""
    out = []
    for r, count in enumerate(rows):
        if r:
            out.append(None)
        out += [[(20 + 16 * c) * scale, top + 16 * r, 16 * scale, 16] for c in range(count)]
    return out


def test_a_window_of_one_row_and_one_of_three_rows():
    said, (layout,) = run([banded(page([[1, 2]]), 38, 24, 0x59)] * 40)
    assert said == ["そら"] and layout["glyphs"] == cells([2], 43)
    assert layout["space"] == [512, 224] and layout["box"] == [0, 38, 512, 24]
    said, layouts = run([banded(page([[1, 2], [7, 3, 4], [5]]), 15, 56, 0x70)] * 40)
    assert said == ["そら\nメロー\n国"] and layouts[-1]["glyphs"] == cells([2, 3, 1], 20)


def test_a_blank_between_characters_has_no_box_and_a_row_outside_the_band_none():
    said, (layout,) = run([banded(page([[1, None, 2]]), 38, 24, 0x59)] * 40)
    assert said == ["そ　ら"] and layout["glyphs"] == [[20, 43, 16, 16], None, [52, 43, 16, 16]]
    said, (layout,) = run([banded(page([[1], [2]]), 38, 24, 0x59)] * 40)       # the band shows the first row only
    assert layout["glyphs"] == [[20, 43, 16, 16], None, None]


def test_the_boxes_go_when_the_next_line_loads_or_the_window_shuts():
    shown = banded(page([[1, 2]]), 38, 24, 0x59)
    for then in (banded(page([[1, 2]], idle=False), 38, 24, 0x59), banded(page([[1, 2]], open_=False), 38, 24, 0x59)):
        said, layouts = run([shown] * 40 + [then] * 5)
        assert [bool(e.get("closed")) for e in layouts] == [False, True]


def test_a_picture_256_wide_halves_the_boxes_across():
    _, (layout,) = run([banded(page([[1, 2]]), 38, 24, 0x59)] * 40, picture=(256, 224))
    assert layout["space"] == [256, 224] and layout["glyphs"] == cells([2], 43, scale=0.5)


def test_a_state_loaded_says_the_page_and_its_boxes_anew():
    said, layouts = run([banded(page([[1, 2]]), 38, 24, 0x59)] * 80, loaded_at=45)
    assert said == ["そら", "そら"] and [e["glyphs"] for e in layouts if not e.get("closed")] == [cells([2], 43)] * 2


def test_a_picture_that_changes_width_is_told_again():
    _, layouts = run([banded(page([[1, 2]]), 38, 24, 0x59)] * 50, picture=(512, 224), switch=(45, (256, 224)))
    assert [(e["space"], e["glyphs"]) for e in layouts] == [([512, 224], cells([2], 43)),
                                                           ([256, 224], cells([2], 43, scale=0.5))]
