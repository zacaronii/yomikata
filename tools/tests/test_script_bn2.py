"""Boku no Natsuyasumi 2 (games/ps2/SCPS-15026.lua): the text panel's page is the message a word points at, from
the code another word gives; it is said once the panel is whole (opacity 0x80), the state word says a page is up
(3), and the page has stood 3 frames. Rows lose the wide space they start with. Invented text."""

import os
import struct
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
SCRIPT = ROOT / "games/ps2/SCPS-15026.lua"
TABLE = (ROOT / "games/ps2/SCPS-15026.tbl").read_bytes()
MESSAGE_AT = 0x0BF0000                    # where the invented message is in RAM
MESSAGE, ON, STATE, ALPHA = 0x27BBC0, 0x27BBC8, 0x27DA90, 0x2615D4
CODES = {"　": 0x0000, "「": 0x0017, "」": 0x0018, "あ": 0x0073, "い": 0x0075, "か": 0x007C, "ん": 0x00C2,
         "一": 0x0117, "日": 0x0148}
NEW_LINE, END, PAGE_END = 0x8001, 0x8000, 0x8002


class Game:
    def __init__(self):
        self.ram = bytearray(0x2000000)
        for address, word in ((0x00100008, 0x3C02002A), (0x0010000C, 0x3C030042), (0x00200000, 0x24020001)):
            struct.pack_into("<I", self.ram, address, word)

    def message(self, codes, on=0, up=True, alpha=0x80):
        body = b"".join(struct.pack("<H", c) for c in codes)
        self.ram[MESSAGE_AT:MESSAGE_AT + len(body)] = body
        struct.pack_into("<I", self.ram, MESSAGE, MESSAGE_AT)
        struct.pack_into("<I", self.ram, ON, on)
        struct.pack_into("<I", self.ram, STATE, 3 if up else 9)
        struct.pack_into("<I", self.ram, ALPHA, alpha)

    def set(self, address, value):
        struct.pack_into("<I", self.ram, address, value)

    def memory(self):
        ram = bytes(self.ram)

        def read(address: int, size: int) -> bytes:
            return ram[address:address + size] if address < len(ram) else b""
        return read


class Run:
    def __init__(self, game: Game):
        self.game, self.frame, self.events = game, 0, []
        self.reader = rd.Reader(game.memory(), platform="ps2", game_id="SCPS-15026", data={"tbl": TABLE})
        self.reader.load(bundle(SCRIPT), SCRIPT.name)
        self.reader.picture(640, 448)

    def tick(self, n: int = 1):
        for _ in range(n):
            self.frame += 1
            self.reader.read = self.game.memory()
            self.reader.frame(self.frame)
            self.events += [e for kind, e in self.reader.take() if kind == "text"]

    def said(self):
        return [e["text"] for e in self.events]


def codes(text: str):
    return [NEW_LINE if ch == "\n" else CODES[ch] for ch in text]


def test_a_page_is_said_after_it_has_stood_three_frames_with_its_rows_wide_space_dropped():
    game = Game()
    game.message(codes("あい「か\n　一日」") + [END])
    run = Run(game)
    run.tick(3)
    assert run.said() == []
    run.tick(1)
    assert run.said() == ["あい「か\n一日」"]
    run.tick(10)
    assert len(run.said()) == 1


def test_a_later_page_starts_at_the_code_given_and_loses_its_first_wide_space():
    message = codes("あい「か") + [PAGE_END, 0x0030] + codes("　ん」") + [END]
    game = Game()
    game.message(message)
    run = Run(game)
    run.tick(5)
    game.set(ON, 6)
    run.tick(5)
    assert run.said() == ["あい「か", "ん」"]


def test_nothing_is_said_while_the_panel_fades_in_or_no_page_is_up():
    game = Game()
    game.message(codes("あい") + [END], alpha=0x40)
    run = Run(game)
    run.tick(10)
    game.message(codes("あい") + [END], up=False)
    run.tick(10)
    assert run.said() == []
    game.message(codes("あい") + [END])
    run.tick(5)
    assert run.said() == ["あい"]


def test_the_same_message_again_after_the_panel_went_is_said_again():
    game = Game()
    game.message(codes("かん") + [END])
    run = Run(game)
    run.tick(5)
    game.set(STATE, 0)
    run.tick(5)
    game.set(STATE, 3)
    run.tick(5)
    assert run.said() == ["かん", "かん"]


def test_a_kanji_not_in_the_table_reads_as_a_replacement_character():
    game = Game()
    game.message([CODES["あ"], 0x05A0, END])
    run = Run(game)
    run.tick(5)
    assert run.said() == ["あ\ufffd"]


def test_another_build_is_refused():
    game = Game()
    game.set(0x00100008, 0)
    with pytest.raises(Exception, match="another build"):
        Run(game)
