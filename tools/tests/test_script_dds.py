"""The Digital Devil Saga games' reader (lib/dds3msg.lua) on made-up memory: pages with who speaks, a window still
coming in, a choice, the voice's function left out. Every line here is invented."""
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
GAMES = {"SLPM-65597": (0x3D71AC, ((0x120000, 0xA7A00632), (0x19B63C, 0x0C0676AC))),
         "SLPM-65795": (0x4523CC, ((0x120000, 0x26F70001), (0x1A28C0, 0x26020024)))}
SECTION, WINDOW, OTHER = 0x1200000, 0x1300000, 0x1310000


class Game:
    def __init__(self, gid, wrong=False):
        self.ram = bytearray(0x2000000)
        self.list, checks = GAMES[gid]
        for at, word in checks:
            self.word(at, word ^ wrong)
        table = ROOT / f"games/ps2/{gid}.tbl"
        self.codes = {v: k for k, v in tbl.load([table]).chars.items()}
        self.frame = 0
        self.reads = 0
        self.r = rd.Reader(self.read, platform="ps2", game_id=gid, data={"tbl": table.read_bytes()})
        self.r.load(bundle(ROOT / f"games/ps2/{gid}.lua"), f"{gid}.lua")

    def read(self, a, n):
        self.reads += 1
        return bytes(self.ram[a:a + n]) if a + n <= len(self.ram) else b""

    def word(self, at, *values):
        struct.pack_into(f"<{len(values)}I", self.ram, at, *values)

    def put(self, text):
        return b"".join(b"\n" if c == "\n" else self.codes[c] for c in text)

    def section(self, records, names):
        """records: (speaker, [page bytes]) or [answer bytes]; gives their addresses."""
        at, free, out = SECTION, SECTION + 0x1000, []
        self.ram[at + 8:at + 12] = b"MSG1"
        self.word(at + 0x18, len(records))
        for k, r in enumerate(records):
            record, free = free, free + 0x100
            choice = isinstance(r, list)
            parts = r if choice else r[1]
            struct.pack_into("<2H", self.ram, record + 24, *((0, len(r)) if choice else (len(parts), r[0])))
            for n, b in enumerate(parts):
                self.ram[free:free + len(b) + 1] = b + b"\0"
                self.word(record + (32 if choice else 28) + 4 * n, free)
                free += len(b) + 1
            free = (free + 63) & ~63
            self.word(at + 0x20 + 8 * k, int(choice), record)
            out.append(record)
        self.word(at + 0x20 + 8 * len(records), free, len(names))
        for n, name in enumerate(names):
            self.word(free + 4 * n, free + 0x40 + 0x40 * n)
            self.ram[free + 0x40 + 0x40 * n:free + 0x40 + 0x40 * n + len(name) * 2] = self.put(name)
        return out

    def window(self, message, page, up=4, answers=0, cursor=0, record=3, at=WINDOW):
        self.word(self.list + 0x14 * record, at)
        self.word(at, 0x3000 | up, SECTION)
        self.word(at + 0xC, 0x00FFFFF0)
        self.word(at + 0x2C, message)
        struct.pack_into("<H", self.ram, at + 0x3C, page)
        struct.pack_into("<2H", self.ram, at + 0x54, cursor, answers)

    def run(self, frames=25):
        for _ in range(frames):
            self.frame += 1
            self.r.frame(self.frame)
        return [(e["channel"], e.get("speaker") or "", e["text"]) for e in self.r.take("text")]


@pytest.fixture(params=GAMES)
def g(request):
    return Game(request.param)


def told(g):
    shows, wait = b"\xf2\x08\xff\xff", b"\xf1\x04"
    one = shows + b"\xf4\x13\x06\xff\x16\x01" + b"\xf2\x07\x81\xff" + g.put("きょうは\nいい天気だ") + b"\n" + wait
    two = shows + g.put("出かけようか?") + b"\n" + wait
    return g.section([(0, [one, two]), [g.put("はい"), g.put("いいえ")], (0xFFFF, [two])], ["声の人"])


def test_pages_with_who_speaks_once_each(g):
    talk, _, alone = told(g)
    g.window(talk, 0, up=2)
    assert g.run() == []                                       # still coming in
    g.window(talk, 0)
    assert g.run(19) == [] and g.run(1) == [("dialogue", "声の人", "きょうは\nいい天気だ")]
    assert g.run() == []
    g.window(talk, 1)
    assert g.run() == [("dialogue", "声の人", "出かけようか?")]
    g.window(alone, 0)
    assert g.run() == [("dialogue", "", "出かけようか?")]


def test_a_films_subtitle_is_said_while_it_passes(g):
    """It never comes to wait for the button; one that does isn't said before."""
    line, shows = g.put("雨が来る") + b"\n", b"\xf2\x08\xff\xff\xf2\x07\x81\xff"
    for end in (b"\xf2\x14\x9b\x01", b"\xf2\x15\x00\x00"):
        passing, waits = g.section([(0xFFFF, [shows + line + end]), (0xFFFF, [shows + line + b"\xf1\x04"])], [])
        g.window(waits, 0, up=3)
        assert g.run() == []
        g.window(passing, 0, up=3)
        assert g.run(4) == [] and g.run(1) == [("dialogue", "", "雨が来る")] and g.run() == []
        g.window(0, 0, up=0)
        g.run(2)
        g.window(passing, 0, up=3)
        assert g.run() == [("dialogue", "", "雨が来る")]        # closed, and up again
        g.window(0, 0, up=0)
        g.run(2)


def test_a_choice_is_said_with_the_page_over_it(g):
    talk = told(g)[0]
    g.window(talk, 2)
    assert g.run() == []                                       # past its last page, and no choice waits
    g.window(talk, 2, up=0x24, answers=3)
    assert g.run() == []                                       # the count isn't that of the choice that follows
    g.window(talk, 2, up=0x24, answers=2)
    assert g.run() == [("choice", "声の人", "はい\nいいえ\n出かけようか?")]
    g.window(talk, 2, up=0x24, answers=2, cursor=1)
    assert g.run() == []                                       # only the cursor moved


def test_a_films_choice_is_read_off_its_glyphs(g):
    """No message is up, and nothing in the window names the choice."""
    told(g)
    g.window(0, 0, up=0x23, answers=2)
    rows, free = (0x00A00000, 0x00A00100), 0x00A01000
    for n, text in enumerate(("はい", "いいえ")):
        codes = g.put(text)
        g.word(rows[n] + 0x18, len(text), free)
        g.word(rows[n] + 0x24, rows[n - 1] if n else 0)
        for k in range(len(text)):
            g.word(free, 0x0BDA0000 | codes[2 * k] << 8 | codes[2 * k + 1])
            g.word(free + 0x28, free + 0x34 if k + 1 < len(text) else 0)
            free += 0x34
    assert g.run() == []                                       # its rows aren't there yet
    g.word(WINDOW + 0x48, rows[1])
    assert g.run() == [("choice", "", "はい\nいいえ")] and g.run() == []
    g.window(0, 0, up=0, answers=0)
    assert g.run() == []
    g.window(0, 0, up=0x23, answers=2)
    assert g.run() == [("choice", "", "はい\nいいえ")]          # closed, and asked again


def test_a_section_is_walked_once_for_a_message(g):
    """A window may stay up for minutes, and a host may read memory over a connection."""
    page = g.put("雨が来る") + b"\n"
    last = g.section([(0xFFFF, [page])] * 200, [])[-1]
    g.window(last, 0)
    assert g.run(1) == []
    g.reads = 0
    assert g.run(25) == [("dialogue", "", "雨が来る")] and g.reads < 25 * 120       # 64 records, and the window's own
    other = g.section([(0xFFFF, [page])] * 3 + [(0xFFFF, [g.put("はい")])], [])[-1]
    g.window(other, 0)                                         # another section at the same place in memory
    assert g.run() == [("dialogue", "", "はい")]


def test_two_windows_and_one_that_goes(g):
    talk, _, alone = told(g)
    g.window(talk, 0)
    g.window(alone, 0, record=5, at=OTHER)
    assert {t for _, _, t in g.run()} == {"きょうは\nいい天気だ", "出かけようか?"}
    g.word(g.list + 0x14 * 3, 0)
    assert g.run() == []
    g.window(talk, 0)
    assert g.run() == [("dialogue", "声の人", "きょうは\nいい天気だ")]


def test_what_is_no_window_says_nothing(g):
    talk = told(g)[0]
    g.window(talk, 0)
    g.word(WINDOW + 0xC, 0)
    assert g.run() == []
    g.window(talk + 4, 0)
    assert g.run() == []


@pytest.mark.parametrize("gid", GAMES)
def test_another_build(gid):
    with pytest.raises(rd.ScriptError, match="another build"):
        Game(gid, wrong=True)


def test_the_tables_are_nocturnes_where_the_fonts_are():
    """The three fonts draw the same characters in the same order up to Nocturne's last."""
    noc, one, two = (tbl.load([ROOT / f"games/ps2/{g}.tbl"]).chars for g in ("SLPM-65242", *GAMES))
    assert all(noc[c] == one[c] == two[c] for c in noc)
    assert {c: v for c, v in one.items() if v != two[c]} == {b"\x8d\xbf": "ħ"}      # each game's own money
