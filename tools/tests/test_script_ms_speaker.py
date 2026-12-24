"""Moonlight Syndrome (games/ps1/SLPS-01001.lua): the speaker of a page is the one the script's 00 27 nn names,
right before the text mark that opened the page or the texts it follows on from; only nn = 0 in the prologue is
known (ミカ). And a page that goes on along the row it was on is said from the start of that row. Invented text."""

import struct

from test_script_ms_layout import OLD, Run, cells, row
from test_scripts import sparse

WAITING, PROLOGUE, OTHER_CHAPTER = 2, 36, 94
MARK, END, BREAK = b"\x80\x00", b"\xFF\xFF", b"\xFF\xFC"


def memory(script: bytes, spots, labels: int = PROLOGUE):
    """The window reading `script` to its last end code, the sprites `spots` drawn and faded in."""
    offset = len(script) - 2
    drawn = b"".join(struct.pack("<IIhhI", 0x03000000, 0x7C808080, x, y, 0) for x, y in spots)
    return sparse({0x80017278: struct.pack("<I", 0x0C005CF9), 0x80021C74: struct.pack("<I", 0x0C009385),
                   0x8002FD3C: struct.pack("<I", 0x0C00BE00),
                   0x8008BEF0: struct.pack("<III", 0x80150000, offset, labels),
                   0x8008BF00: struct.pack("<i", WAITING), 0x8008F0E4: bytes([0x80]), 0x8008E33C: bytes([0]),
                   0x8008F640: drawn.ljust(16 * 256, b"\0"), 0x80092F20: struct.pack("<I", len(spots)),
                   0x80150000: script + bytes(64)})


def text(words: str) -> bytes:
    return MARK + cells(words) + END


def speakers(script: bytes, labels: int = PROLOGUE):
    run = Run()
    run.reader.read = memory(script, OLD + row(160, 32, 45, 57, 71), labels)
    run.reader.frame(1)
    return [(e["text"], e.get("speaker") or None) for kind, e in run.reader.take() if kind == "text"]


def test_a_text_right_after_00_27_00_is_mikas_in_the_prologue():
    assert speakers(b"\x12\x00\x27\x00" + text("きょうは")) == [("きょうは", "ミカ")]


def test_a_page_after_a_break_keeps_the_speaker_of_the_text_it_follows():
    script = b"\x12\x00\x27\x00" + MARK + cells("あめ") + BREAK + END + text("きょうは")
    assert speakers(script) == [("きょうは", "ミカ")]


def test_an_unknown_speaker_or_chapter_or_none_named_gives_no_speaker():
    assert speakers(b"\x12\x00\x27\x02" + text("きょうは")) == [("きょうは", None)]
    assert speakers(b"\x12\x00\x27\x00" + text("きょうは"), OTHER_CHAPTER) == [("きょうは", None)]
    assert speakers(b"\x12\x34\x56\x78" + text("きょうは")) == [("きょうは", None)]


def test_a_page_going_on_along_its_row_is_said_from_the_start_of_that_row():
    run = Run()
    first = OLD + row(160, 32, 45)
    run.show("あの", first)
    run.show("あのね", first + row(160, 58))
    assert run.said() == ["あの", "あのね"]


def test_a_page_going_on_to_a_new_row_is_said_from_that_row():
    run = Run()
    first = OLD + row(160, 32, 45)
    run.show("あの", first)
    run.show("あの\nね", first + row(176, 32))
    assert run.said() == ["あの", "ね"]
