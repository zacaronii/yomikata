"""Pocket Monsters Black's layout (games/nds/IRBJ.lua, lib/pokemon5.lua, lib/pokemon5_widths.lua): each character's
cell from the printer's pen, which starts its +0x24 into the window's bitmap (the bitmap's corner in tiles at its
+3 and +4), steps by the font's widths and goes a row down by the printer's +0x26; only on the 256 by 384 picture,
and none for a page with a command in it. White's script lays out nothing. Invented text."""

import os

import pytest

from yomikata import reader as rd
from yomikata.bundle import bundle

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

from test_scripts import ROOT, white_message  # noqa: E402

TEXT, PRINTER, BMP = 0x02200006, 0x02100000, 0x02180000
BLACK, WHITE = b"POKEMON B\0\0\0IRBJ", b"POKEMON W\0\0\0IRAJ"


def memory(message: bytes, at: int, corner=(1, 19), size=(30, 4), start: int = 8, pitch: int = 16,
           header: bytes = BLACK, busy: int = 1):
    """Main memory with the message at 0x02200000, a printer (its mark, its word pointing `at` into the message,
    the bitmap's pointer 0x0C before that word, `busy` 4 before it (0 once its message is done and the window
    shut), the pen's first x and the rows' step after it) and its bitmap."""
    ram = bytearray(0x400000)

    def put(address: int, data: bytes):
        ram[address - 0x02000000:address - 0x02000000 + len(data)] = data
    put(0x023FFE00, header)
    put(0x02200000, message)
    word = PRINTER + 0x2C
    put(PRINTER, b"tcbl.c")
    put(word - 0x0C, BMP.to_bytes(4, "little"))
    put(word - 4, busy.to_bytes(4, "little"))
    put(word, at.to_bytes(4, "little"))
    put(word + 0x24, start.to_bytes(2, "little") + bytes([pitch]))
    put(BMP, bytes([0xB2, 0x7F, 1, corner[0], corner[1], size[0], size[1]]))

    def read(address: int, size_: int) -> bytes:
        begin = address - 0x02000000
        return bytes(ram[begin:begin + size_]) if 0 <= begin < len(ram) else b""
    return read


def run(message: bytes, at: int, picture=(256, 384), game="IRBJ", **kwargs):
    header = BLACK if game == "IRBJ" else WHITE
    with rd.Reader(memory(message, at, header=header, **kwargs), platform="nds", game_id=game) as r:
        r.picture(*picture)
        r.load(bundle(ROOT / f"games/nds/{game}.lua"), f"{game}.lua")
        events = []
        for frame in range(1, 41):
            r.frame(frame)
            events += [(kind, e) for kind, e in r.take() if kind in ("text", "layout")]
    return events


def test_cells_step_by_the_fonts_widths_from_the_bitmaps_corner():
    message = white_message(["あッ　い", 0xFFFE, "う！", 0xF000, 0xBE01, 0, "か"])
    [(_, said), (_, layout)] = run(message, TEXT + 2 * 10, corner=(2, 1), start=4)
    assert said["text"] == "あッ　い\nう！"
    x, y = 2 * 8 + 4, 8
    assert layout["glyphs"] == [[x, y, 12, 16], [x + 12, y, 10, 16], None, [x + 30, y, 12, 16], None,
                                [x, y + 16, 11, 16], [x + 11, y + 16, 9, 16]]
    assert layout["box"] == [16, 8, 240, 32]
    assert layout["space"] == [256, 384]


def test_after_a_scroll_the_last_two_rows_are_the_windows_two():
    message = white_message(["あ", 0xFFFE, "い", 0xF000, 0xBE00, 0, "う", 0xF000, 0xBE01, 0, "か"])
    [(_, said), (_, layout)] = run(message, TEXT + 2 * 10, pitch=16)
    assert said["text"] == "い\nう"
    assert layout["glyphs"] == [[16, 152, 12, 16], None, [16, 168, 11, 16]]


def test_a_page_with_a_command_or_on_another_picture_isnt_laid_out():
    coloured = white_message([0xF000, 0xFF00, 1, 2, "あい", 0xF000, 0xBE01, 0, "う"])
    assert [kind for kind, _ in run(coloured, TEXT + 2 * 9)] == ["text"]
    plain = white_message(["あい", 0xF000, 0xBE01, 0, "う"])
    assert [kind for kind, _ in run(plain, TEXT + 2 * 5, picture=(256, 192))] == ["text"]


def test_whites_script_lays_out_nothing():
    plain = white_message(["あい", 0xF000, 0xBE01, 0, "う"])
    assert [kind for kind, _ in run(plain, TEXT + 2 * 5, game="IRAJ")] == ["text"]
