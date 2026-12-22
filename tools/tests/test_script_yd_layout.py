"""Yuuyami Doori Tankentai's layout (games/ps1/SLPS-02274.lua): the game draws a page from a list of textured quads
in work RAM (0x80081A64 points to it; 40 bytes a quad, its tag word first; walked while its entries are quads, as
the word that says how far the page fills it reads 0 at some frames' ends), one for each character, its texture
the character's cell in the cache (so the cell says which character).
A box is the quad's texture width and one dot after it, 16 high, placed from the quad once it is drawn whole (a
character grows from its middle when it comes up). A space has no box; a page is laid out once each of its
characters has a quad. Invented text and invented pictures."""

import os
import struct

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle
from yomikata.romfont import text_hash

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, sparse  # noqa: E402

SCENE_TABLE, PAGE, SHOWN = 0x80094014, 0x80167A20, 0x8008191C
DRAWS = 0x80081A64
SCRIPT, LIST = 0x80120000, 0x80141000
CHARACTERS = "あいうえおかきくけこ"
SPACE = "　"


def picture(n: int) -> list[int]:
    """An invented 16-row picture for character n: a row of bits each, all different."""
    return [((n + 1) * 0x0101 + r * 0x1111 * (n + 3)) & 0xFFFF | 0x8000 for r in range(16)]


def hashed(rows: list[int]) -> bytes:
    return b"".join(struct.pack(">H", r) for r in rows)


def glyphs_file() -> bytes:
    return "".join(f"{text_hash(hashed(picture(n)))}={ch}\n" for n, ch in enumerate(CHARACTERS)).encode()


def vram(page: str) -> bytes:
    """Video memory with the page's characters drawn into the cache, a cell each (a space's cell as the game's)."""
    out = bytearray(b"\xFF" * (1024 * 512 * 2))
    for i, ch in enumerate(page.replace("\n", "")):
        rows = [0xFF00] * 16 if ch == SPACE else picture(CHARACTERS.index(ch))
        x, y = 832 + 6 * (i % 10), 24 * (i // 10)
        for r, bits in enumerate(rows):
            line = bytearray(8)
            for k in range(8):
                hi = 0 if bits & (1 << (15 - 2 * k)) else 0xF        # the left pixel: a byte's low nibble
                lo = 0 if bits & (1 << (14 - 2 * k)) else 0xF
                line[k] = hi | (lo << 4)
            at = ((y + r) * 1024 + x) * 2
            out[at:at + 8] = line
    return bytes(out)


def script(page: str) -> bytes:
    """The scene's script with the one page: a code a character (its index), rows apart."""
    out = b""
    rows = page.split("\n")
    for r, row in enumerate(rows):
        if r:
            out += struct.pack("<HH", 0xFFFF, 0x0000)
        for k, ch in enumerate(row):
            code = 0x3FF if ch == SPACE else CHARACTERS.index(ch) + 1
            out += struct.pack("<HH", code, 0x0000 if k == len(row) - 1 else 0x0200)
    return out + struct.pack("<HH", 0xFFFF, 0x0100)


def quad(cell: int, x: int, y: int, w: int, h: int = 16, uw: int | None = None) -> bytes:
    """A list entry: the quad drawing cache cell `cell`, trimmed to `uw` dots of texture, at x, y, w by h."""
    uw = w if uw is None else uw
    u, v = 24 * (cell % 10) + 2, 24 * (cell // 10)
    corners = [(x, y, u, v), (x + w, y, u + uw, v), (x, y + h, u, v + 16), (x + w, y + h, u + uw, v + 16)]
    words = [0x09000000, 0x2C808080]
    for k, (cx, cy, cu, cv) in enumerate(corners):
        words.append((cy << 16) | cx)
        extra = 0x7A54 if k == 0 else (0x000D if k == 1 else 0)
        words.append((extra << 16) | (cv << 8) | cu)
    return struct.pack("<10I", *words)


def memory(page: str, quads: list[bytes], shown: int = 1, filled: int = 0):
    drawn = b"".join(quads)
    return sparse({0x80011194: struct.pack("<I", 0x0C0076C8), 0x8003E424: struct.pack("<I", 0x0C00FAA5),
                   SHOWN: bytes([shown]), 0x8009516C: bytes(4), PAGE: bytes([1]),
                   SCENE_TABLE: bytes(0x14) + struct.pack("<I", SCRIPT),
                   DRAWS: struct.pack("<III", LIST, 0, LIST + 0x2000) + struct.pack("<I", filled),
                   SCRIPT: script(page) + bytes(16), LIST: drawn + bytes(80)})


class Run:
    def __init__(self):
        self.frame, self.events = 0, []
        data = {p.suffix[1:]: p.read_bytes() for p in (ROOT / "games/ps1").glob("SLPS-02274.*")
                if p.suffix not in (".lua", ".json")}
        data["glyphs"] = glyphs_file()
        self.reader = rd.Reader(memory("", []), platform="ps1", game_id="SLPS-02274", data=data,
                                regions={"vram": vram("")})
        self.reader.load(bundle(ROOT / "games/ps1/SLPS-02274.lua"), "SLPS-02274.lua")
        self.reader.picture(320, 240)
        self.reader.take()

    def show(self, page: str, quads: list[bytes], frames: int = 1, shown: int = 1):
        self.reader.read = memory(page, quads, shown)
        self.reader.regions["vram"] = vram(page)
        for _ in range(frames):
            self.frame += 1
            self.reader.frame(self.frame)
            self.events += [(kind, e) for kind, e in self.reader.take() if kind in ("text", "layout")]

    def said(self):
        return [e["text"] for kind, e in self.events if kind == "text"]

    def layouts(self):
        return [(None if e.get("closed") else e) for kind, e in self.events
                if kind == "layout" and e["window"] == "dialogue"]


def test_each_character_gets_its_quad_by_cell():
    run = Run()
    quads = [quad(0, 100, 194, 9), quad(1, 110, 194, 12), quad(2, 123, 194, 7),
             quad(3, 90, 214, 10), quad(4, 101, 214, 14)]
    run.show("あいう\nえお", quads, frames=25)
    assert run.said() == ["あいう\nえお"]
    [layout] = run.layouts()
    assert layout["space"] == [320, 240]
    assert layout["glyphs"] == [[100, 194, 10, 16], [110, 194, 13, 16], [123, 194, 8, 16], None,
                                [90, 214, 11, 16], [101, 214, 15, 16]]
    assert layout["box"] == [90, 194, 41, 36]


def test_a_character_still_growing_waits_for_its_full_size():
    run = Run()
    # The second character's quad is 5 by 11 of its 8 dots: no layout until it is drawn whole at (121, 194).
    run.show("かき", [quad(0, 108, 194, 12), quad(1, 122, 196, 5, 11, uw=8)], frames=25)
    assert run.layouts() == []
    run.show("かき", [quad(0, 108, 194, 12), quad(1, 121, 194, 8)], frames=2)
    assert run.layouts()[-1]["glyphs"] == [[108, 194, 13, 16], [121, 194, 9, 16]]


def test_the_list_out_of_order_still_goes_by_cell():
    run = Run()
    run.show("くけ", [quad(1, 120, 194, 10), quad(0, 108, 194, 11)], frames=25)
    assert run.layouts()[-1]["glyphs"] == [[108, 194, 12, 16], [120, 194, 11, 16]]


def test_a_space_has_no_box():
    run = Run()
    run.show("こ　あ", [quad(0, 100, 194, 10), quad(2, 118, 194, 9)], frames=25)
    assert run.layouts()[-1]["glyphs"] == [[100, 194, 11, 16], None, [118, 194, 10, 16]]


def test_laid_out_once_every_character_has_its_quad():
    run = Run()
    run.show("あいう", [quad(0, 100, 194, 9)], frames=25)
    assert run.said() == ["あいう"] and run.layouts() == []
    run.show("あいう", [quad(0, 100, 194, 9), quad(1, 110, 194, 9), quad(2, 120, 194, 9)], frames=2)
    [layout] = run.layouts()
    assert layout["glyphs"] == [[100, 194, 10, 16], [110, 194, 10, 16], [120, 194, 10, 16]]


def test_the_layout_closes_when_the_subtitle_goes():
    run = Run()
    quads = [quad(0, 100, 194, 9), quad(1, 110, 194, 9)]
    run.show("えお", quads, frames=25)
    run.show("えお", quads, shown=0)
    assert run.layouts()[-1] is None
    run.show("えお", quads, frames=25)
    run.reader.state_loaded()
    run.events += [(kind, e) for kind, e in run.reader.take() if kind == "layout"]
    assert run.layouts()[-1] is None


def test_a_longer_pages_leftovers_after_the_list_are_not_taken():
    run = Run()
    # This page's two quads, then a former page's (cells 1 and 2 again, elsewhere): a cell's first quad is its own.
    quads = [quad(0, 100, 194, 9), quad(1, 110, 194, 9), quad(1, 60, 214, 9), quad(2, 72, 214, 9)]
    run.show("えお", quads, frames=25)
    assert run.layouts()[-1]["glyphs"] == [[100, 194, 10, 16], [110, 194, 10, 16]]
