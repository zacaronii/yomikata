"""Ghost Trick (games/nds/BGTJ.lua): a talk box ends with 0xFF02 (no word). Read from a single moment (after a load,
or a snap offline), the page starts just past the last box's end, not at the last 0xFF15. Invented text."""

import os

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

from test_scripts import ROOT, ghost_trick_memory, ghost_trick_words

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

KANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん"
TBL = "\n".join(f"{0x40 + i:02X}00={ch}" for i, ch in enumerate(KANA)).encode()


PAD = bytes(0x1000)                      # memory before the scene, as the page's start is looked for backwards


def said_at(script: bytes, at: int) -> list[str]:
    """What the script says with AT at `at`: typed out, it stands on the box's end."""
    script, at = PAD + script, at + len(PAD)
    with rd.Reader(ghost_trick_memory(script, at), platform="nds", game_id="BGTJ", data={"tbl": TBL}) as r:
        r.load(bundle(ROOT / "games/nds/BGTJ.lua"), "BGTJ.lua")
        r.frame(1)
        return [e["text"] for e in r.take("text")]


def test_a_box_read_from_one_moment_starts_past_the_last_box_end():
    BOX, ROW = 0xFF02, 0xFF01
    script = ghost_trick_words(0xFF2D, 1, 0, "あいう", ROW, "かき", BOX, "さしす", ROW, "たち", BOX)
    assert said_at(script, 0x02160000 + len(script) - 2) == ["さしす\nたち"]


def test_the_first_box_of_a_scene_still_starts_at_the_scene():
    BOX, ROW = 0xFF02, 0xFF01
    first = ghost_trick_words(0xFF2D, 1, 0, "あいう", ROW, "かき", BOX)
    assert said_at(first + ghost_trick_words("さし", BOX), 0x02160000 + len(first) - 2) == ["あいう\nかき"]


def test_the_two_words_after_0xff10_are_not_read_as_characters():
    BOX = 0xFF02
    script = ghost_trick_words(0xFF2D, 1, 0, 0xFF0F, 0xFF10, 1, 0x28, "まみ", BOX)
    assert said_at(script, 0x02160000 + len(script) - 2) == ["まみ"]
