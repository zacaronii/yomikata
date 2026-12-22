"""Twilight Syndrome's layout (lib/twilight.lua, games/ps1/SLPS-00102.lua and SLPS-00405.lua): where each character
is drawn is in a list of 14-byte records (x and y at +8 and +10) 0xF1E bytes before the shown cell, the window's
rows that still show, from their first character. While the window waits its last record is the mark; a code that
sets where a row starts draws a blank record first. A character's box is the step to the next in its row, 14 after
the last, 16 high. Invented text."""

import os
import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata import tbl
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
GAMES = {
    "SLPS-00102": {"chapter": "ch0", "newline": "0281", "checks": {0x80011A9C: 0x0C004333, 0x80011A0C: 0x34020004,
                                                                  0x80011934: 0x34020005},
                   "word": (0x8004AA1C, 0xAFBF0020), "offset": 0x800A4CEA, "shown": 0x800A4CEE, "state": 0x800A4CE4},
    "SLPS-00405": {"chapter": "ch5", "newline": "00A8", "checks": {0x80010634: 0x0C0042F5, 0x8001065C: 0x0C0050A7,
                                                                  0x80010664: 0x0C004DCD},
                   "word": (0x80041C78, 0xAFB200B8), "offset": 0x800AAABE, "shown": 0x800AAAC2, "state": 0x800AAAB8},
}
WAITING, CHOOSING = 0xFFFE, 0xFFFF


def codes_of(game: str) -> dict:
    back = {}
    for name in ("tbl", GAMES[game]["chapter"]):
        for code, ch in tbl.parse((ROOT / f"games/ps1/{game}.{name}").read_text(encoding="utf-8")).chars.items():
            back.setdefault(ch, code)
    back["\n"] = bytes.fromhex(GAMES[game]["newline"])
    return back


def record(x: int, y: int) -> bytes:
    return struct.pack("<BBHHHhhh", 0, 0, 0, 21, 32704, x, y, -1)


def rows_drawn(rows, top=152, left=10, step=14, pitch=19, blank=()):
    """The records of rows of `rows` characters each, the first on the window's top row; a row in `blank` starts
    with a blank record 3 to the left of its first character."""
    out = []
    for r, n in enumerate(rows):
        y = top + pitch * r
        if r in blank:
            out.append(record(left - 3, y))
        out += [record(left + step * i, y) for i in range(n)]
    return out


def memory(game: str, text: str = "", records=(), state: int = 0, mark: bool = False):
    """The page `text`, read to its end, with `records` drawn; `mark` adds the window's mark after them."""
    g = GAMES[game]
    back = codes_of(game)
    head = b"\x82\x00" + b"\x00\x89"
    body = b"".join(back[ch] for ch in text) + b"\xFF\xFF"
    drawn = list(records) + ([record(200, 210)] if mark else [])
    shown = len(records) - (0 if mark or state in (WAITING, CHOOSING) else 1) if text else 0
    ram = bytearray(0x200000)
    for address, word in g["checks"].items():
        struct.pack_into("<I", ram, address & 0x1FFFFF, word)
    struct.pack_into("<I", ram, g["word"][0] & 0x1FFFFF, g["word"][1])
    struct.pack_into("<H", ram, g["offset"] & 0x1FFFFF, len(head + body) // 2)
    struct.pack_into("<H", ram, g["shown"] & 0x1FFFFF, max(shown, 0))
    struct.pack_into("<H", ram, g["state"] & 0x1FFFFF, state)
    at = (g["shown"] - 0xF1E) & 0x1FFFFF
    ram[at:at + 14 * len(drawn)] = b"".join(drawn)
    ram[0x1FE800:0x1FE800 + len(head + body) + 16] = head + body + b"\x82\x00" * 8
    data = bytes(ram)

    def read(address: int, size: int) -> bytes:
        a = address & 0x1FFFFFFF
        return data[a:a + size] if a < len(data) else b""
    return read


class Run:
    def __init__(self, game: str):
        self.game, self.frame, self.events = game, 0, []
        data = {p.suffix[1:]: p.read_bytes() for p in (ROOT / "games/ps1").glob(f"{game}.*")
                if p.suffix not in (".lua", ".json")}
        self.reader = rd.Reader(memory(game), platform="ps1", game_id=game, data=data)
        script = ROOT / f"games/ps1/{game}.lua"
        self.reader.load(bundle(script), script.name)
        self.reader.picture(320, 240)
        self.reader.take()

    def show(self, *args, frames: int = 1, **kwargs):
        read = memory(self.game, *args, **kwargs)
        for _ in range(frames):
            self.frame += 1
            self.reader.read = read
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [(e["channel"], e["text"]) for kind, e in self.events if kind == "text"]

    def layouts(self, window="dialogue"):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == window]


def cells(rows, top=152, left=10, step=14, pitch=19, last=14):
    """The glyphs of rows of `rows` characters each (None for a row scrolled off), a line break between."""
    out = []
    for r, n in enumerate(rows):
        if r:
            out.append(None)
        if isinstance(n, tuple):
            out += [None] * n[0]
            continue
        y = top + pitch * (r - sum(1 for m in rows[:r] if isinstance(m, tuple)))
        out += [[left + step * i, y, step if i < n - 1 else last, 16] for i in range(n)]
    return out


def test_a_page_that_waits_has_a_box_for_each_character_and_none_for_its_mark():
    run = Run("SLPS-00102")
    run.show("あいうえお\nかきく", rows_drawn([5, 3]), WAITING, mark=True)
    assert run.said() == [("dialogue", "あいうえお\nかきく")]
    [layout] = run.layouts()
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == cells([5, 3])
    assert layout["box"] == [10, 152, 70, 35]


def test_a_row_scrolled_off_the_top_has_no_boxes_and_a_typed_page_is_said_when_it_stands_still():
    run = Run("SLPS-00102")
    text = "あいう\nかきくけ\nさし\nたち\nなにぬ"
    run.show(text, rows_drawn([4, 2, 2, 3]), 0, frames=32)       # typing: the last record is a character
    assert run.said() == [("dialogue", text)]
    assert run.layouts()[-1]["glyphs"] == cells([(3,), 4, 2, 2, 3])


def test_a_blank_record_before_a_row_is_left_out():
    run = Run("SLPS-00102")
    run.show("あいう\nかき", rows_drawn([3, 2], blank=(0,)), WAITING)
    assert run.layouts()[-1]["glyphs"] == cells([3, 2])


def test_records_that_dont_agree_with_the_rows_give_no_layout():
    run = Run("SLPS-00102")
    run.show("あいう\nかき", rows_drawn([3, 4]), WAITING)
    assert run.said() == [("dialogue", "あいう\nかき")]
    assert run.layouts() == []


def test_the_page_gaining_a_part_lays_out_that_part_and_clearing_closes_it():
    run = Run("SLPS-00102")
    run.show("あいう", rows_drawn([3]), WAITING)
    run.show("あいう\nかき", rows_drawn([3, 2]), WAITING)
    run.show()
    assert run.said() == [("dialogue", "あいう"), ("dialogue", "かき")]
    first, second, closed = run.layouts()
    assert first["glyphs"] == cells([3])
    assert second["glyphs"] == [[10, 171, 14, 16], [24, 171, 14, 16]]
    assert closed is None


def test_a_choice_lays_out_its_answers_without_their_colons():
    run = Run("SLPS-00102")
    run.show("あいう\n：かき\n：さしす", rows_drawn([3, 3, 4]), CHOOSING)
    assert run.said() == [("dialogue", "あいう"), ("choice", "かき\nさしす")]
    assert run.layouts()[-1]["glyphs"] == cells([3])
    [choice] = run.layouts("choice")
    assert choice["glyphs"] == [[24, 171, 14, 16], [38, 171, 14, 16], None,
                                [24, 190, 14, 16], [38, 190, 14, 16], [52, 190, 14, 16]]
    run.show()
    assert run.layouts("choice")[-1] is None


def test_kyuumei_hen_has_its_list_as_far_before_its_shown_cell():
    run = Run("SLPS-00405")
    run.show("あいうえ\nかき", rows_drawn([4, 2], left=13), WAITING, mark=True)
    assert run.layouts()[-1]["glyphs"] == cells([4, 2], left=13)
