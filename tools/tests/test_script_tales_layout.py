"""Where Tales of Phantasia's script says its page is drawn: the rows' place from the game's work RAM, a box for each
cell with ink. Invented pictures, which the empty dictionary doesn't know (they read as U+FFFD)."""

import os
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
SCRIPT = ROOT / "games/sfc/SHVC-ATVJ.lua"
HEADER = b"TALES OF PHANTASIA"
MAP, SHOWN, PLACE, BLANK = 0x59C0, 0x20A0, 0x20A3, 0x2540
U = "�"


def moment(rows, place=144, shown=True, mark=0):
    """Memory with rows of cells (True where a cell has ink, its picture a little different for each `mark`), the
    text placed at `place`."""
    ram, vram = bytearray(0x20000), bytearray(0x10000)
    tile = 0x40
    for r in range(3):
        picture = [[0] * 224 for _ in range(16)]
        for c, inked in enumerate(rows[r] if r < len(rows) else []):
            if inked:
                for y in range(2, 14):
                    picture[y][14 * c + 2 + (y + c + mark) % 10] = 1
        for half in (0, 1):
            for t in range(28):
                pixels = [picture[8 * half + y][8 * t:8 * t + 8] for y in range(8)]
                at = MAP + (2 * r + half) * 0x40 + 2 * (2 + t)
                if not any(any(p) for p in pixels):
                    ram[at:at + 2] = BLANK.to_bytes(2, "little")
                    continue
                ram[at:at + 2] = (0x2800 | tile).to_bytes(2, "little")
                for y in range(8):
                    vram[0xE000 + 16 * tile + 2 * y] = sum(bit << (7 - x) for x, bit in enumerate(pixels[y]))
                tile += 1
    ram[SHOWN] = 5 if shown else 0
    ram[PLACE] = place

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0xC0FFC0 <= address < 0xC0FFC0 + len(HEADER):
            return HEADER[address - 0xC0FFC0:address - 0xC0FFC0 + size]
        return b""
    return read, bytes(vram)


def run(moments, loaded_at=None):
    with rd.Reader(moments[0][0], platform="sfc", game_id="SHVC-ATVJ", regions={"vram": moments[0][1]},
                   data={"glyphs": b"# none\n"}) as r:
        r.load(bundle(SCRIPT), "SHVC-ATVJ.lua")
        events = []
        for frame, (read, vram) in enumerate(moments, 1):
            if frame == loaded_at:
                r.state_loaded()
            r.read = read
            r.regions["vram"] = vram
            r.frame(frame)
            events += r.take()
    return [e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def box(r, c, place=144):
    return [16 + 14 * c, place + 8 + 16 * r, 14, 16]


def test_rows_in_a_scene_and_in_narration():
    for place in (144, 64):
        said, (layout,) = run([moment([[True, True], [True]], place=place)] * 30)
        assert said == [U * 2 + "\n" + U]
        assert layout["space"] == [256, 224] and layout["box"] == [16, place + 8, 224, 48]
        assert layout["glyphs"] == [box(0, 0, place), box(0, 1, place), None, box(1, 0, place)]


def test_a_blank_cell_between_characters_and_a_row_indented():
    said, (layout,) = run([moment([[True, False, True], [False, False, True]])] * 30)
    assert said == [U + "　" + U + "\n　　" + U]
    assert layout["glyphs"] == [box(0, 0), None, box(0, 2), None, None, None, box(1, 2)]


def test_the_boxes_go_when_the_text_goes_or_more_is_drawn():
    shown = moment([[True]])
    for then in (moment([[True]], shown=False), moment([[True, True]])):
        said, layouts = run([shown] * 30 + [then] * 3)
        assert [bool(e.get("closed")) for e in layouts][:2] == [False, True]


def test_the_rows_moving_are_told():
    said, layouts = run([moment([[True]])] * 30 + [moment([[True]], place=64)] * 3)
    assert [e["glyphs"] for e in layouts] == [[box(0, 0)], [box(0, 0, 64)]]


def test_a_loaded_state_lays_the_page_out_again():
    said, layouts = run([moment([[True]])] * 30 + [moment([[True]], place=64)] * 30, loaded_at=31)
    assert said == [U, U]
    assert [e["glyphs"] for e in layouts if not e.get("closed")][-1] == [box(0, 0, 64)]


def test_a_page_shown_again_gets_its_boxes_again():
    shown = moment([[True]])
    said, layouts = run([shown] * 30 + [moment([[True]], shown=False)] * 5 + [shown] * 30)
    assert said == [U]
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[-1]["glyphs"] == [box(0, 0)]
    redrawn = moment([[True]], mark=1)                    # the same text drawn anew: other tiles, the same reading
    said, layouts = run([shown] * 30 + [redrawn] * 30)
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
