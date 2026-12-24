"""Final Fantasy VII International's script (games/ps1/SLPS-01057.lua) on made-up memory: a window's string, copied
to one place as it opens, is said once it has stood, with its rows broken, a kanji page's code read and commands
left out; the same string left standing isn't said again, and said again when its window opens again; nothing is
said while no window is open (a fight's own data there); nothing there says nothing; another build is refused.
The table and the lines are made up for the test."""

from pathlib import Path

import pytest

from test_scripts import rd

from yomikata.bundle import bundle

ROOT = Path(__file__).resolve().parents[2]
WINDOW = 0x800D6DA8
OPEN = 0x80071C94
BUILD = {0x80011000: (0x30253D6D).to_bytes(4, "little"), 0x80030000: (0x26109620).to_bytes(4, "little")}
TABLE = "# made up\n10=そ\n11=ら\n12=が\n13=あ\n14=お\n15=い\n3F=　\nDD=「\nDE=」\nFB05=空\n".encode()

SKY = bytes([0xDD, 0xFB, 0x05, 0x12, 0xE7, 0x3F, 0x13, 0x14, 0x15, 0xDE, 0xFF])     # 「空が / 　あおい」
SORA = bytes([0x10, 0x11, 0xFE, 0xD5, 0x12, 0xFF])                                  # そら, a command, が


def memory(string: bytes, build=BUILD, open_=True):
    chunks = {**build, WINDOW: string + b"\0" * 16, OPEN: bytes([1 if open_ else 0])}

    def read(address, size):
        out = bytearray(size)
        for start, data in chunks.items():
            lo, hi = max(address, start), min(address + size, start + len(data))
            if lo < hi:
                out[lo - address:hi - address] = data[lo - start:hi - start]
        return bytes(out)
    return read


def said(moments):
    with rd.Reader(moments[0], platform="ps1", game_id="SLPS-01057", data={"tbl": TABLE}) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-01057.lua"), "SLPS-01057.lua")
        out = []
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
    return out


def test_each_window_in_turn():
    moments = [memory(x) for x in (SKY, SORA) for _ in range(5)]
    assert said(moments) == ["「空が\n　あおい」", "そらが"]


def test_a_string_left_standing_is_said_once():
    assert said([memory(SKY)] * 30) == ["「空が\n　あおい」"]


def test_said_once_it_has_stood():
    assert said([memory(SKY)] * 2) == []
    assert said([memory(SKY)] * 3) == ["「空が\n　あおい」"]


def test_nothing_there():
    assert said([memory(b"\xff")] * 5) == []


def test_another_build():
    with pytest.raises(Exception):
        said([memory(SKY, build={0x80011000: b"\0\0\0\0"})])


def test_nothing_while_no_window_is_open():
    assert said([memory(SKY, open_=False)] * 10) == []


def test_a_window_opened_again_is_said_again():
    moments = [memory(SKY)] * 5 + [memory(SKY, open_=False)] * 3 + [memory(SKY)] * 5
    assert said(moments) == ["「空が\n　あおい」"] * 2
