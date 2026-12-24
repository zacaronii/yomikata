"""Final Fantasy VII International's script (games/ps1/SLPS-01057.lua) on made-up memory, as the game types a window:
four windows, each with its own place (0x100 apart), which a window clears (0xFF first) as it opens and fills a
character at a time. A page is said once it is whole: when it is one of the field's own pages (the strings after the
field's script, cut at 0xE8), with a name code put in from the save's names. So a part typed isn't said, nor what a
fight leaves there, nor a page left standing in another window's place when a new window opens; a page typed again
is said again; a kanji's second byte 0xE8 doesn't cut a page. The table, names and lines are made up for the test."""

import struct
from pathlib import Path

from test_scripts import rd

from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
SLOTS = [0x800D6AA8 + k * 0x100 for k in range(4)]
OPEN = 0x80071C94
SECTION = 0x80115000
NAMES = 0x8009BD98
BUILD = {0x80011000: (0x30253D6D).to_bytes(4, "little"), 0x80030000: (0x26109620).to_bytes(4, "little")}
TABLE = ("# made up\n10=そ\n11=ら\n12=が\n13=あ\n14=お\n15=い\n16=ほ\n17=し\n3F=　\nDD=「\nDE=」\n"
         "FB05=空\nFBE8=星\n").encode()

SKY = bytes([0xDD, 0xFB, 0x05, 0x12, 0xE7, 0x3F, 0x13, 0x14, 0x15, 0xDE])          # 「空が / 　あおい」
SORA = bytes([0x10, 0x11, 0x12])                                                  # そらが
TWO = bytes([0x16, 0x17, 0xE8, 0x13, 0x14])                                       # ほし, a new page, あお
STAR = bytes([0xFB, 0xE8, 0x12])                                                  # 星が: a kanji ending 0xE8
CALLED = bytes([0xEA, 0xE7, 0xDD, 0x15, 0xDE])                                    # a name, then 「い」
NAME0 = bytes([0x10, 0x11])                                                       # the first name: そら


def section(strings):
    """The field's script section with its strings: the table's offset at +4, then a count and an offset each."""
    head = bytearray(16)
    table_at = len(head)
    struct.pack_into("<H", head, 4, table_at)
    offsets, body = [], b""
    first = 2 + 2 * len(strings)
    for s in strings:
        offsets.append(first + len(body))
        body += s + b"\xff"
    return bytes(head) + struct.pack("<H", len(strings)) + b"".join(struct.pack("<H", o) for o in offsets) + body


def memory(slots, strings=(SKY, SORA, TWO, STAR, CALLED), open_=True, names=(NAME0,)):
    """One moment: slots maps a window (0-3) to what its place holds (0xFF added)."""
    chunks = {**BUILD, OPEN: bytes([1 if open_ else 0]), SECTION: section(list(strings))}
    for k in range(4):
        chunks[SLOTS[k]] = b"\0" * 0x100
    for k, held in slots.items():
        chunks[SLOTS[k]] = (held + b"\xff").ljust(0x100, b"\0")
    for i, name in enumerate(names):
        chunks[NAMES + i * 0x84] = (name + b"\xff").ljust(12, b"\xff")

    def read(address, size):
        out = bytearray(size)
        for start, data in chunks.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def typed(page, k=0, others=None, hold=6):
    """A window k opening on page: cleared, typed a byte at a time (a kanji's two together), then left standing."""
    others = dict(others or {})
    moments = [memory({**others, k: b""})] * 3
    i = 0
    while i < len(page):
        i += 2 if 0xFA <= page[i] <= 0xFE else 1
        moments.append(memory({**others, k: page[:i]}))
    return moments + [memory({**others, k: page})] * hold


def said(moments):
    with rd.Reader(moments[0], platform="ps1", game_id="SLPS-01057", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-01057.lua"), "SLPS-01057.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
    return out


def test_a_typed_page_in_another_window_is_said_whole_once():
    assert said(typed(SKY, k=1)) == ["「空が\n　あおい」"]


def test_each_window_place_is_read():
    for k in range(4):
        assert said(typed(SORA, k=k)) == ["そらが"]


def test_a_part_typed_page_is_not_said():
    slow = [memory({0: b""})] * 3 + [memory({0: SKY[:4]})] * 20
    assert said(slow) == []


def test_a_page_not_the_fields_own_is_not_said():
    assert said(typed(bytes([0x13, 0x13, 0x13]))) == []


def test_both_pages_of_a_string():
    assert said(typed(TWO[:2]) + typed(TWO[3:])) == ["ほし", "あお"]


def test_a_kanji_ending_e8_does_not_cut_a_page():
    assert said(typed(STAR)) == ["星が"]


def test_a_name_is_put_in_from_the_save():
    assert said(typed(NAME0 + CALLED[1:])) == ["そら\n「い」"]


def test_a_page_left_in_another_place_is_not_said_again():
    first = typed(SKY, k=0)
    second = typed(SORA, k=1, others={0: SKY})
    assert said(first + second) == ["「空が\n　あおい」", "そらが"]


def test_a_page_typed_again_is_said_again():
    assert said(typed(SORA) + typed(SORA)) == ["そらが", "そらが"]


def test_a_page_standing_when_the_script_starts_is_not_said():
    assert said([memory({0: SKY})] * 10) == []


def test_nothing_while_no_window_is_open():
    moments = [memory({0: b""}, open_=False)] * 3 + [memory({0: SORA}, open_=False)] * 10
    assert said(moments) == []
