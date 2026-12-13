"""lib/yarudora_choice.lua: a choice in Yarudora Vol. 1-4 is said once for each time the game goes into its menu
routine, with its answers, whatever the count of mode records holding the choice does meanwhile. The counts are from
play, the answers made up."""

import os
import struct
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
ROUTINE, RING = 0x80027C14, 0x8009BBD0          # Vol. 3's
STACK, STACK_SIZE = 0x801FFB00, 0x480
BACK, OTHER = 0x80027BD8, 0x80031000            # the way back from a call to the routine, and from another call
SCENE, SAVE_PROMPT, NAME_PROMPT = 0x801FFD74, 0x801FFD8C, 0x801FFCCC    # where the way back is, by kind of menu


def bundle_text(source: str) -> str:
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "t.lua"
        path.write_text(source, encoding="utf-8")
        return bundle(path, ROOT)


def menu(answers: list[bytes], most: int = 4, longest: int = 0x24, after: bytes = b"") -> bytes:
    """A menu as the game keeps it: the most answers it can have, the most bytes of one, then a record an answer."""
    out = bytearray(0x55 + (longest + 5) * (most + 1))
    struct.pack_into("<HHI", out, 4, 1, most, longest)
    for i, answer in enumerate(answers):
        at = 0x55 + i * (longest + 5)
        out[at:at + 3 + len(answer) + 1] = b"\x01" + bytes([len(answers) - 1 - i, 0x80]) + answer + b"\0"
        out[at + 3 + len(answer) + 1:at + longest + 5] = after[:longest + 1 - len(answer)]
    return bytes(out[:0x55 + (longest + 5) * (most + 1)])


FIRST, SECOND, PROMPT, NONE = 0x8015BAD0, 0x80153914, 0x80169BDC, 0x80170000
MENUS = {FIRST: menu([b"one", b"two"]), SECOND: menu([b"three", b"  four ", b"five"]),
         PROMPT: menu([b"yes", b"no"], most=2, longest=10), NONE: menu([])}


def memory(count: int, words: dict[int, int]):
    """`count` of the 64 mode records hold the choice, the others a film; `words` are on the stack."""
    stack = bytearray(STACK_SIZE)
    for at, word in words.items():
        struct.pack_into("<I", stack, at - STACK, word)
    chunks = {STACK: bytes(stack), BACK - 8: struct.pack("<I", 0x0C000000 | (ROUTINE & 0x0FFFFFFF) >> 2),
              OTHER - 8: struct.pack("<I", 0x0C001234), **MENUS,
              **{RING + i * 0x60: struct.pack("<I", 0x00010010 if i < count else 0x00A00010) for i in range(64)}}

    def read(address, size):
        for start, data in chunks.items():
            if start <= address < start + len(data):
                return data[address - start:address - start + size]
        return b""
    return read


def choices(moments, loaded_at=()):
    """What is said at which moment (count, words on the stack), a savestate loaded before some."""
    lua = ('local w = require("lib.yarudora_choice").watch(%d, function(s) return s end)\n'
           'function frame() return w.frame() or "" end\nfunction loaded() w.loaded() end' % ROUTINE)
    out = []
    with rd.Reader(memory(0, {}), platform="ps1") as r:
        r.load(bundle_text(lua))
        for i, (count, words) in enumerate(moments):
            r.read = memory(count, words)
            if i in loaded_at:
                r.eval("loaded()")
            text = r.eval("frame()")
            if text:
                out.append((i, text))
    return out


def said(moments, loaded_at=()):
    """The moments at which a choice is said."""
    return [i for i, _ in choices(moments, loaded_at)]


UP, OTHER_UP, GONE = {SCENE: BACK, SCENE + 8: FIRST}, {SCENE: BACK, SCENE + 8: SECOND}, {}


def test_a_menu_over_a_moving_film_is_said_once():
    """Vol. 3's first menu, every frame of it as played: the call is on the stack a frame before the count moves; the
    count goes to 1 for twelve frames, back to 0, then up to 9 and round 6, 7, 8, 9 until the answer is pressed; the
    call is gone on the next frame, the count twelve frames later. Said once, on the call's first frame."""
    before = [(0, GONE)] * 3
    menu = [(n, UP) for n in [0] + [1] * 12 + [0] * 21 + [1, 2, 3, 3, 4, 5, 6, 6, 7, 8, 9] + [6, 7, 8, 9] * 39]
    after = [(n, GONE) for n in [7] * 4 + [4] * 8 + [0] * 5]
    assert len(menu) == 3268 - 3068 + 1
    assert said(before + menu + after) == [len(before)]


def test_a_rise_of_the_count_alone_says_nothing():
    """A record holding the choice with no menu up, as in Vol. 2's controls screen (four of them)."""
    assert said([(0, GONE)] * 2 + [(1, GONE)] * 12 + [(0, GONE)] * 3 + [(4, GONE)] * 5) == []


def test_a_menu_shown_again_is_said_again():
    """Double Cast: the count is 64 while the menu is up, falls only to 59 once it is answered, and goes to 64 again as
    the menu comes back: said both times, and not for the 64 the count still holds just after the answer."""
    moments = [(0, GONE)] + [(64, UP)] * 5 + [(64, GONE)] * 3 + [(63, GONE), (59, GONE), (59, GONE)] + [(64, OTHER_UP)] * 5
    assert said(moments) == [1, 12]


def test_two_menus_close_together_are_both_said():
    """A second menu a frame after the first, the count never falling."""
    assert said([(64, UP)] * 4 + [(64, GONE)] + [(64, OTHER_UP)] * 4) == [0, 5]


def test_prompts_are_menus_too():
    """The prompts to save and to rename the hero have the call elsewhere on the stack; Vol. 3's holds no record. The
    one to rename keeps its answers in shorter records."""
    save, name = {SAVE_PROMPT: BACK, SAVE_PROMPT + 8: FIRST}, {NAME_PROMPT: BACK, NAME_PROMPT + 8: PROMPT}
    assert choices([(0, GONE), (29, save), (29, save), (0, GONE), (0, name), (0, name)]) == [
        (1, "one\ntwo"), (4, "yes\nno")]


def test_the_answers_are_said_in_their_order_on_screen():
    """A row each, in the order of their records and not of their numbers (the game shuffles them), the spaces around
    them dropped; what an earlier, longer string left after one isn't read."""
    assert choices([(1, OTHER_UP)]) == [(0, "three\nfour\nfive")]
    left = {**MENUS, FIRST: menu([b"one", b"two"], after=b"left of it\0")}
    old, MENUS[FIRST] = MENUS[FIRST], left[FIRST]
    try:
        assert choices([(1, UP)]) == [(0, "one\ntwo")]
    finally:
        MENUS[FIRST] = old


def test_a_menu_with_the_last_ones_answers_is_waited_on_then_said():
    """The same answers again may be the last menu's, still there: others are waited for, 30 frames, or until the menu
    is answered; the menu is said in any case."""
    assert choices([(0, UP), (0, GONE)] + [(0, UP)] * 40) == [(0, "one\ntwo"), (31, "one\ntwo")]
    assert choices([(0, UP), (0, GONE)] + [(0, UP)] * 5 + [(0, OTHER_UP)] * 5) == [(0, "one\ntwo"), (7, "three\nfour\nfive")]
    assert choices([(0, UP), (0, GONE)] + [(0, UP)] * 5 + [(0, GONE)] * 5) == [(0, "one\ntwo"), (7, "one\ntwo")]


def test_a_menu_whose_answers_cannot_be_read_is_said_as_a_choice():
    """No answers where the menu is kept, or nothing like a menu there: "[choice]", after 30 frames or at its end."""
    for at in (NONE, 0, 0x1234, RING):
        assert choices([(0, {SCENE: BACK, SCENE + 8: at})] * 40) == [(29, "[choice]")]
    assert choices([(0, {SCENE: BACK})] * 4 + [(0, GONE)] * 3) == [(4, "[choice]")]


def test_a_savestate_with_a_menu_up_is_said_and_one_just_after_an_answer_is_not():
    """Loaded with the menu up it is said (again, if it was up before the load); with the count still 64 and the menu
    gone, nothing is."""
    assert said([(64, UP), (64, UP), (64, UP), (64, GONE)], loaded_at=(0, 2)) == [0, 2]
    assert said([(64, GONE), (63, GONE), (59, GONE)], loaded_at=(0,)) == []


def test_other_words_on_the_stack_are_not_a_menu():
    """The way back from a call to something else, a place in the routine's caller that isn't after the call, and
    numbers: nothing, with every record holding the choice."""
    assert said([(64, {SCENE: OTHER, SAVE_PROMPT: BACK + 4, NAME_PROMPT: BACK + 2, 0x801FFD00: 0x10010})] * 3) == []


@pytest.mark.parametrize("game, routine", [("SCPS-10053", 0x80026E60), ("SCPS-10056", 0x80026AD8),
                                           ("SCPS-10067", 0x80027C14), ("SCPS-10069", 0x80027BCC)])
def test_each_script_watches_its_own_routine(game, routine):
    """The four scripts share the rule; each names its game's routine."""
    assert f"local MENU = 0x{routine:08X}" in bundle(ROOT / f"games/ps1/{game}.lua")
