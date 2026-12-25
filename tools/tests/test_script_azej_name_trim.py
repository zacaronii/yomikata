r"""AZEJ (games/nds/AZEJ.lua) on made-up memory: the player's name is trimmed by whole characters, and a one-page talk
shown again after the talk's word goes back to zero is said again.
A name whose last character's last byte is 0x80 (ダ U+30C0, む U+3080) once lost that byte to a byte class trim, and
the broken name stopped the script."""
import struct

import pytest

from test_script_azej_talk_ruby import FILE, STORY, TALK, ROOT, bmg, text, sparse, rd, bundle

NAME = 0x020EBDD8
NAME_TAG = struct.pack("<H", 0x1A) + bytes([6, 0xFE, 0, 0])


def run(reads):
    """Each read for one frame; gives the texts said and the log lines."""
    with rd.Reader(reads[0], platform="nds", game_id="AZEJ") as r:
        r.load(bundle(ROOT / "games/nds/AZEJ.lua"), "AZEJ.lua")
        said, logs = [], []
        for frame, read in enumerate(reads, 1):
            r.read = read
            r.frame(frame)
            for kind, e in r.take():
                (said if kind == "text" else logs).append(e["text"] if kind == "text" else e)
    return said, logs


def talk(message, at_char, name=None, up=True, pad=" "):
    data = bmg(message)
    at = FILE + data.index(text(at_char))
    chunks = {0x023FFE00: b"ZELDA_DS:PH\0AZEJ", FILE - 0x20000: b"\0" * 0x20000 + data,
              STORY: b"\0\0\0\0", TALK: struct.pack("<I", at if up else 0)}
    if name is not None:
        chunks[NAME] = text(name + pad * (8 - len(name))) + b"\0\0"
    return sparse(chunks)


@pytest.mark.parametrize("name, pad", [("ナダ", " "), ("おさむ", " "), ("ナダ", "\u3000"), ("ラン", "\u3000"),
                                       ("ナダ ", "\u3000")])
def test_a_page_with_the_players_name(name, pad):
    message = text("やあ、") + NAME_TAG + text("！\nげんき") + b"\0\0"
    said, logs = run([talk(message, "げ", name, pad=pad)] * 8)
    assert said == ["やあ、" + name.rstrip() + "！\nげんき"], logs


def test_a_one_page_talk_shown_twice_is_said_twice():
    message = text("かんばん\nですよ") + b"\0\0"
    said, logs = run([talk(message, "で")] * 5 + [talk(message, "で", up=False)] * 30 + [talk(message, "で")] * 5)
    assert said == ["かんばん\nですよ"] * 2, logs
