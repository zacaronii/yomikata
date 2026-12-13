"""games/n64/NUS-NAFJ.lua on made-up memory: a page is said once the bubble has typed to its wait, from the bubble's own
place in the message, with who speaks; a choice's answers once they are put up. Every line here is invented."""
import os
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
TABLE = ROOT / "games/n64/NUS-NAFJ.tbl"
CODES = {v: k for k, v in tbl.load([TABLE]).chars.items()}
WAIT, CLEAR, END, OPEN = b"\x7f\x04", b"\xcd\x7f\x02", b"\x7f\x00", b"\x7f\x0d"


def put(text):
    return b"".join(b"\xcd" if c == "\n" else CODES[c] for c in text)


class Game:
    def __init__(self, build=0x0C017F52):
        self.ram = bytearray(0x800000)
        for at, word in ((0x60004, build), (0xA80C0, 0x0C029F68), (0xED020, 0x0C03BF30)):
            self.word(at, word)
        self.frame = 0
        self.r = rd.Reader(self.read, platform="n64", game_id="NUS-NAFJ", data={"tbl": TABLE.read_bytes()})
        self.r.load(bundle(ROOT / "games/n64/NUS-NAFJ.lua"), "NUS-NAFJ.lua")

    def read(self, address, size):
        at = address - 0x80000000
        return bytes(self.ram[at:at + size]) if 0 <= at < len(self.ram) else b""

    def word(self, at, value):
        self.ram[at:at + 4] = value.to_bytes(4, "big")

    def message(self, number, body):
        self.word(0x141FF0, 1), self.word(0x141FF4, number), self.word(0x141FF8, len(body))
        self.ram[0x142000:0x142400] = body.ljust(0x400, b"\0")

    def at(self, start, at, ticks=1):
        self.word(0x1426AC, start), self.word(0x1426B0, at)
        for _ in range(ticks):
            self.frame += 1
            self.r.frame(self.frame)
        return [(e["channel"], e.get("speaker") or "", e["text"]) for e in self.r.take("text")]

    def speaks(self, name):
        self.word(0x142430, 0x80200000 if name else 0)
        self.ram[0x142F68:0x142F6E] = put(name).ljust(6, b"\x20")

    def answers(self, *rows):
        for k, row in enumerate(rows):
            self.ram[0x1425F4 + 10 * k:0x1425FE + 10 * k] = put(row).ljust(10, b"\0")
            self.word(0x14261C + 4 * k, len(row))


ONE, TWO = "きょうは　\nいいてんき！", "ボタンを　ひろった。"


def test_a_page_is_said_at_its_wait_with_who_speaks():
    g, first, second = Game(), put(ONE) + WAIT, put(TWO) + WAIT
    g.speaks("ネコ")
    g.message(7, first + CLEAR + second + END)
    assert g.at(0, 0) == [] and g.at(0, 4) == []                              # typing
    assert g.at(0, len(first), 5) == [("dialogue", "ネコ", "きょうは\nいいてんき！")]
    start = len(first + CLEAR)
    assert g.at(start, start, 9) == [] and g.at(start, start + 3) == []
    g.speaks("")
    assert g.at(start, start + len(second)) == [("dialogue", "", TWO)]
    g.r.close()


def test_a_page_the_message_ends_on_and_one_with_two_waits():
    g, a, b = Game(), put("ひとつめ\n") + WAIT, put("ふたつめ")
    g.message(7, a + b + END)
    assert g.at(0, len(a) + 2) == [("dialogue", "", "ひとつめ")]              # a little past the wait still says it
    assert g.at(0, len(a + b)) == [("dialogue", "", "ひとつめ\nふたつめ")]
    g.r.close()


def test_the_same_words_again_are_said_again_once_typed_again():
    g, page = Game(), put(TWO) + WAIT
    g.message(7, page + END)
    assert len(g.at(0, len(page))) == 1 and g.at(0, len(page), 20) == []
    g.at(0, 0)
    assert len(g.at(0, len(page))) == 1
    g.message(8, page + END)                                                  # another message that says the same
    assert len(g.at(0, len(page))) == 1
    g.r.close()


def test_answers_are_said_once_they_are_put_up():
    g, asks = Game(), put("どっち？") + b"\x7f\x16\x00\x21\x00\x22" + WAIT      # 0x21 and 0x22 aren't text
    g.message(7, asks + OPEN + b"\x7f\x0f\x00\x01" + END)
    g.answers("こっち", "あっちだよ", "ふるいもの")
    assert g.at(0, len(asks)) == [("dialogue", "", "どっち？")]
    assert g.at(0, len(asks + OPEN), 9) == [("choice", "", "こっち\nあっちだよ")]
    g.r.close()


def test_commands_are_no_text_whatever_their_bytes():
    g = Game()
    page = b"\x7f\x09\x7f\x04\x00" + put("あめ") + b"\x7f\x50\x01\x02\x03\x04" + put("です") + b"\x7f\x13\x7f\x04\x7f\x04"
    g.message(7, page + WAIT + END)
    assert g.at(0, len(page)) == []                                           # a wait among a command's own bytes isn't one
    assert g.at(0, len(page + WAIT)) == [("dialogue", "", "あめです")]
    g.r.close()


def test_nothing_is_said_of_words_that_hold_no_place():
    g, page = Game(), put(TWO) + WAIT
    g.message(7, page + END)
    assert g.at(0x3F800000, 0x3F800000) == [] and g.at(5, 2) == [] and g.at(0, len(page) + 500) == []
    g.word(0x141FF0, 0)
    assert g.at(0, len(page)) == []
    g.r.close()


def test_another_build_is_refused():
    with pytest.raises(rd.ScriptError, match="another build"):
        Game(build=0)
