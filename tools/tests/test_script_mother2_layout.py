"""Where Mother 2's script says its text is drawn: the message window's place from the game's own record of it, the
rows followed as they scroll, and a box only where the map of the screen has the character. The lines are made up."""

import struct
from pathlib import Path

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
TABLE = (ROOT / "tables/sfc/SHVC-MB.tbl").read_bytes()
CELL = {}
for code, ch in tbl.parse(TABLE.decode()).chars.items():
    CELL.setdefault(ch, struct.unpack("<H", code)[0])
BLANK = CELL["　"]
BASE, SLOT_OF, RECORDS, BUFFERS, SCREEN, SCROLL = 0x7E0000, 0x8C26, 0x89C8, 0x61F6, 0x8176, 0x39


class Game:
    def __init__(self):
        self.ram, self.frame, self.slot = bytearray(0x20000), 0, 1
        self.ram[0x514E:0x515A] = b"\x7F\x9C\xDD\x9C\x3B\x9D\x99\x9D\xF7\x9D\x55\x9E"
        self.at, self.rows = (12, 1), []
        self.show()
        self.r = rd.Reader(self.read, platform="sfc", game_id="SHVC-MB", data={"tbl": TABLE})
        self.r.load(bundle(ROOT / "games/sfc/SHVC-MB.lua"), "SHVC-MB.lua")

    def read(self, a, n):
        return bytes(self.ram[a - BASE:a - BASE + n]) if BASE <= a and a + n <= BASE + len(self.ram) else b""

    def put(self, at, *words):
        struct.pack_into(f"<{len(words)}H", self.ram, at, *words)

    def show(self, *rows, draw=True):
        """The window with these rows in its buffer and, as the game then does, on the map of the screen."""
        self.rows = rows
        self.put(SLOT_OF, *[0xFFFF] * 8)
        if not rows:
            return self
        self.put(SLOT_OF + 2, self.slot)
        self.put(RECORDS - 2 + 0x4C * self.slot, 1, *self.at, 17, 6)
        cells = []
        for i in range(3):
            row = [CELL[c] for c in (rows[i] if i < len(rows) else "").ljust(17, "　")]
            cells += [row, [c + 0x10 for c in row]]
        for i, row in enumerate(cells):
            self.put(BUFFERS + 0x3F0 * self.slot + 34 * i, *row)
            if draw:
                self.put(SCREEN + 64 * (self.at[1] + 1 + i) + 2 * (self.at[0] + 1), *[c + 0x2000 for c in row])
        return self

    def run(self, frames=25):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        events = self.r.take()
        return [e["text"] for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


def boxes(text, places):
    """What a layout is to say of `text`: each line's (row, first column), or None for one without boxes."""
    out = []
    for line, place in zip(text.split("\n"), places):
        if out:
            out.append(None)
        for n in range(len(line)):
            out.append(None if place is None else (104 + 8 * (place[1] + n), 15 + 16 * place[0], 8, 16))
    return out


def glyphs(layout):
    return [tuple(g) if g else None for g in layout["glyphs"]]


def test_a_text_s_boxes_are_its_cells_one_for_each_character():
    g = Game()
    (text,), (layout,) = g.show("◆はれた。", "　あめ　ゆき").run()
    assert text == "◆はれた。\n　あめ　ゆき" and len(layout["glyphs"]) == len(text)
    assert glyphs(layout) == boxes(text, [(0, 0), (1, 0)])
    assert layout["window"] == "message" and tuple(layout["space"]) == (256, 224)
    assert tuple(layout["box"]) == (96, 7, 152, 64)
    assert g.run(100) == ([], [])                              # nothing changed: not reported again


def test_boxes_go_up_with_their_rows_and_end_where_they_leave():
    g = Game()
    g.show("◆はれた。", "　あめ", "◆ゆき").run()
    said, (layout,) = g.show("　あめ", "◆ゆき").run(1)
    assert said == [] and glyphs(layout) == boxes("◆はれた。\n　あめ\n◆ゆき", [None, (0, 0), (1, 0)])
    assert g.show("　あめ", "◆ゆき", "　か").run(3) == ([], [])        # the next row types: the text said stands where it did
    (text,), (layout,) = g.show("　あめ", "◆ゆき", "　かぜ").run()
    assert text == "　かぜ" and glyphs(layout) == boxes(text, [(2, 0)])
    said, layouts = g.show("はな", "そら", "うみ").run(1)               # another page altogether
    assert said == [] and len(layouts) == 1 and not layouts[0].get("glyphs")


def test_the_end_of_a_row_said_later_has_its_own_columns():
    g = Game()
    g.show("◆はれ").run()
    (text,), layouts = g.show("◆はれた。", "　あめ").run()
    assert text == "た。\n　あめ" and glyphs(layouts[-1]) == boxes(text, [(0, 3), (1, 0)])


def test_a_window_that_closes_closes_its_layout_once():
    g = Game()
    g.show("◆はれ").run()
    said, (layout,) = g.show().run()
    assert said == [] and not layout.get("glyphs")
    assert g.run() == ([], [])


def test_the_window_s_place_is_read_not_fixed():
    g = Game()
    g.slot, g.at = 4, (3, 10)
    (text,), (layout,) = g.show("◆はれ").run()
    assert glyphs(layout)[0] == (32, 87, 8, 16) and tuple(layout["box"]) == (24, 79, 152, 64)
    g.at = (5, 12)
    said, (layout,) = g.show("◆はれ").run()
    assert said == [] and glyphs(layout)[0] == (48, 103, 8, 16)
    g.put(SCROLL, 4, 0xFFFE)                                   # the layer itself moved: 4 to the left, 2 down
    assert glyphs(g.run()[1][0])[0] == (44, 105, 8, 16)


def test_what_another_window_covers_has_no_box():
    g = Game()
    g.show("◆はれた。").run()
    for row in (2, 3):
        g.put(SCREEN + 64 * row + 2 * 15, 0x3C12, 0x2000 + CELL["か"])
    said, (layout,) = g.run()
    want = boxes("◆はれた。", [(0, 0)])
    assert said == [] and glyphs(layout) == want[:2] + [None, None] + want[4:]


def test_a_question_s_answers_have_boxes_and_a_moved_cursor_loses_its_own():
    g = Game()
    (text,), (layout,) = g.show("◆いく？", "　▶はい　　いいえ").run()
    assert glyphs(layout) == boxes(text, [(0, 0), (1, 0)])
    said, (layout,) = g.show("◆いく？", "　　はい　▶いいえ").run(1)
    want = boxes(text, [(0, 0), (1, 0)])
    assert said == [] and [w for w, b in zip(want, glyphs(layout)) if b is None and w] == [want[6], want[10]]


def test_a_state_loaded_says_the_text_and_its_boxes_anew():
    g = Game()
    first = g.show("◆はれ").run()
    g.r.state_loaded()
    said, layouts = g.run()
    assert said == first[0] and glyphs(layouts[-1]) == glyphs(first[1][0])
