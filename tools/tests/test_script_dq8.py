"""Dragon Quest VIII's reader: the glyphs laid out in its windows, read through a font's own table. Every line here is
invented, and the fonts are made for the test."""

import struct
from pathlib import Path

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/ps2/SLPM-65888.lua"
SLOTS, FIGHT, MENU = 0x3D766C, 0x411678, 0x3F62C4
LARGE, SMALL = 0x442A80, 0x441A80
WINDOWS, SIZE = 0x00900000, 0x2078
STORY, ANSWERS = WINDOWS, WINDOWS + SIZE
FIGHTS, SHOP = WINDOWS + 4 * SIZE, WINDOWS + 8 * SIZE
MESSAGE, LIST = 9, 1
ROW, END, PAGE, STAR, BRACKET = 0xFF00, 0xFF01, 0xFF03, 0xFD22, 0xFD23
CHARS = "Aあめがくるはれたいえ　ハルさん！"


class Game:
    def __init__(self, build=True):
        self.ram, self.frame, self.reads = bytearray(0x2000000), 0, 0
        if build:
            self.word(0x2F74A0, 0x27BDFFD0), self.word(0x2F7C30, 0x282D)
        for at, chars in ((LARGE, CHARS), (SMALL, CHARS[::-1])):
            struct.pack_into("<4H", self.ram, at, 88, 330, len(chars), 0)
            table = b"".join(c.encode("cp932").ljust(2, b" ") for c in chars)
            self.ram[at + 8:at + 8 + len(table)] = table
        self.word(SLOTS, STORY), self.word(SLOTS + 0x3C, ANSWERS), self.word(FIGHT, FIGHTS)
        self.word(STORY + 0x188, MESSAGE), self.word(ANSWERS + 0x188, LIST)
        self.r = rd.Reader(self.read, platform="ps2", game_id="SLPM-65888")

    def read(self, a, n):
        self.reads += 1
        return bytes(self.ram[a:a + n]) if a + n <= len(self.ram) else b""

    def load(self):
        self.r.load(bundle(SCRIPT), "SLPM-65888.lua")
        return self

    def word(self, at, value):
        struct.pack_into("<I", self.ram, at, value)

    def show(self, window, *parts, page=0, small=False):
        chars = CHARS[::-1] if small else CHARS
        codes = [c for p in parts for c in ([p] if isinstance(p, int) else [chars.index(x) for x in p])]
        for i, code in enumerate(codes):
            struct.pack_into("<H", self.ram, window + 0x1D4 + 8 * i, code)
        self.word(window + 0x11D4, len(codes)), self.word(window + 0x134, page), self.word(window + 0xAC, small)

    def run(self, frames=5):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        return [(e["channel"], e.get("speaker") or None, e["text"]) for e in self.r.take("text")]


def test_a_page_is_said_once_with_its_speaker_and_again_after_the_window_closed():
    g = Game().load()
    for _ in range(2):
        g.show(STORY, "ハル", BRACKET, "あめ　", ROW, "　はれた！", END)
        assert g.run() == [("dialogue", "ハル", "「あめ\nはれた！")] and g.run() == []
        g.show(STORY)
        assert g.run() == []


def test_someone_without_a_name_keeps_the_star_as_drawn():
    g = Game().load()
    g.show(STORY, STAR, BRACKET, "あめ", END)
    assert g.run() == [("dialogue", None, "＊「あめ")]


def test_a_message_added_below_another_is_said_alone_and_not_again_when_the_first_has_gone():
    g = Game().load()
    g.show(STORY, "ハル", BRACKET, "あめ", END)
    assert g.run() == [("dialogue", "ハル", "「あめ")]
    g.show(STORY, "ハル", BRACKET, "あめ", PAGE, "さん", BRACKET, "はれ", END, page=1)
    assert g.run() == [("dialogue", "さん", "「はれ")]
    g.show(STORY, "さん", BRACKET, "はれ", END)
    assert g.run() == []


def test_a_list_of_answers_is_a_choice():
    g = Game().load()
    g.show(STORY, "はれ", END), g.show(ANSWERS, "はい", ROW, "いいえ")
    assert g.run() == [("dialogue", None, "はれ"), ("choice", None, "はい\nいいえ")]


def test_a_fight_s_two_windows_are_both_said():
    g = Game().load()
    g.show(FIGHTS, "ハルさん"), g.show(FIGHTS + SIZE, "はれた")
    assert g.run() == [("dialogue", None, "ハルさん"), ("dialogue", None, "はれた")]


def test_a_shop_s_message_is_read_only_while_its_window_is_up():
    g = Game().load()
    g.word(SHOP + 0x188, MESSAGE), g.show(SHOP, STAR, BRACKET, "あめ", END)
    assert g.run() == []
    g.word(MENU, SHOP)
    assert g.run() == [("dialogue", None, "＊「あめ")]
    g.word(SHOP + 0x188, 0), g.show(SHOP, "はれ", END)
    assert g.run() == []


def test_a_window_with_the_small_font_is_read_by_that_font():
    g = Game().load()
    g.show(STORY, "Aはれ", END, small=True)
    assert g.run() == [("dialogue", None, "Aはれ")]


def test_a_page_that_stands_is_read_in_blocks_and_decoded_once():
    g = Game().load()
    g.run()
    g.reads = 0
    assert g.run(50) == []
    closed, g.reads = g.reads, 0
    page = "\n".join(["あめがくるはれたいえ" * 2] * 3)
    codes = [p for row in page.split("\n") for p in (row, ROW)]
    g.show(STORY, *codes, END)
    assert g.run(2) == [("dialogue", None, page)] and g.reads < 60
    g.reads = 0
    assert g.run(50) == [] and g.reads <= closed + 50 * 3             # its words, its glyphs, its font's count
    before = g.reads
    for frame in range(50):                                    # its colours and places change as it is drawn
        for i in range(60):
            struct.pack_into("<2hB", g.ram, STORY + 0x1D4 + 8 * i + 2, i, frame, frame)
        assert g.run(1) == []
    assert g.reads == 2 * before
    g.show(STORY, "はれ", *codes[1:], END)                     # one that differs in its codes alone
    assert g.run() == [("dialogue", None, "はれ\n" + "\n".join(page.split("\n")[1:]))]


@pytest.mark.parametrize("anew", ["state", "count"])
def test_a_font_s_characters_are_read_anew(anew):
    g = Game().load()
    g.show(STORY, "あめ", END)
    assert g.run() == [("dialogue", None, "あめ")]
    struct.pack_into("2s", g.ram, LARGE + 8 + 2 * CHARS.index("め"), "さ".encode("cp932"))
    if anew == "state":
        g.r.state_loaded()
    else:
        struct.pack_into("<H", g.ram, LARGE + 4, len(CHARS) - 1)
    assert g.run() == [("dialogue", None, "あさ")]


def test_a_character_of_one_byte_is_shift_jis_too():
    g = Game().load()
    struct.pack_into("<2s", g.ram, LARGE + 8 + 2 * CHARS.index("A"), "ｱ".encode("cp932") + b"\0")
    g.show(STORY, "Aめ", END)
    assert g.run() == [("dialogue", None, "ｱめ")]


def test_another_build_is_refused():
    with pytest.raises(rd.ScriptError, match="another build"):
        Game(build=False).load()
