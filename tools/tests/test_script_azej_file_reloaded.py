"""AZEJ (games/nds/AZEJ.lua) on made-up memory and lines: when another scene's message file is loaded over the place
of the one found before, its pages are cut by its own table of messages, not the old file's."""
import struct

from test_script_azej_talk_ruby import FILE, STORY, TALK, ROOT, text, sparse, rd, bundle


def bmg(messages):
    """A message file of several messages, as test_script_azej_talk_ruby.py's bmg makes one."""
    body, starts = b"\0\0", []
    for m in messages:
        starts.append(len(body))
        body += text(m) + b"\0\0"
    inf = b"INF1" + struct.pack("<IHH", 16 + 8 * len(starts), len(starts), 8) + b"\0" * 4
    inf += b"".join(struct.pack("<II", s, 0) for s in starts)
    dat = b"DAT1" + struct.pack("<I", 8 + len(body)) + body
    return b"MESGbmg1" + struct.pack("<I", 0x20 + len(inf) + len(dat)) + b"\0" * 20 + inf + dat


def memory(data, at_char):
    at = FILE + data.index(text(at_char))
    return sparse({0x023FFE00: b"ZELDA_DS:PH\0AZEJ", FILE - 0x20000: b"\0" * 0x20000 + data,
                   STORY: b"\0\0\0\0", TALK: struct.pack("<I", at)})


def said(reads):
    out = []
    with rd.Reader(reads[0], platform="nds", game_id="AZEJ") as r:
        r.load(bundle(ROOT / "games/nds/AZEJ.lua"), "AZEJ.lua")
        for frame, read in enumerate(reads, 1):
            r.read = read
            r.frame(frame)
            out += [e["text"] for e in r.take("text")]
    return out


FIRST = bmg(["あ", "かきくけこ\nさしすせそたちつてとなにぬねの"])
SECOND = bmg(["らりるれろわをんがぎぐ", "まみむ\nめも"])
THIRD = bmg(["あいう", "かきくけこさしすせそたちつてとなにぬねのはひふへほ"])


def test_the_second_file_alone():
    assert said([memory(SECOND, "め")] * 3) == ["まみむ\nめも"]


def test_the_second_file_loaded_where_the_first_was():
    got = said([memory(FIRST, "さ")] * 3 + [memory(SECOND, "め")] * 3)
    assert got == ["かきくけこ\nさしすせそたちつてとなにぬねの", "まみむ\nめも"]


def test_the_second_file_after_another_first_page():
    assert said([memory(THIRD, "い")] * 3 + [memory(SECOND, "め")] * 3) == ["あいう", "まみむ\nめも"]
