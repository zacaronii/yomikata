"""Policenauts (games/ps1/SLPS-00215.lua): when the window goes and comes back on a message of more than one page
with the game's copy unchanged, the last page's boxes don't come back (it may be back on its first page); a
one-page message shown again gets its boxes again. Invented codes."""

import test_script_pn_layout as L
from test_scripts import ROOT, pn_codes, pn_memory
from yomikata import reader as rd
from yomikata.bundle import bundle

TWO = "あいう#Wかきくけこさ"
ONE = "かきくけこさ"


def mem(message, next_page, shown=True, stack=0x80080B18):
    base = pn_memory(message, next_page=next_page, stack=stack)
    extra = {L.SPRITE: L.sprite(), L.PACKET: L.packet()} if shown else {}

    def read(address, size):
        block = bytearray((base(address, size) or b"").ljust(size, b"\0"))
        for start, data in extra.items():
            for k, byte in enumerate(data):
                if 0 <= start + k - address < size:
                    block[start + k - address] = byte
        return bytes(block)
    return read


def run(moments):
    out = []
    with rd.Reader(moments[0], platform="ps1", game_id="SLPS-00215", data=L.DATA) as r:
        r.load(bundle(ROOT / "games/ps1/SLPS-00215.lua"), "SLPS-00215.lua")
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            out.append([("closed" if e.get("closed") else len(e["glyphs"])) for k, e in r.take() if k == "layout"])
    return out


def test_a_message_of_two_pages_shown_again_keeps_no_layout():
    second = len(pn_codes("あいう#W"))
    gone = mem(TWO, 0, shown=False, stack=None)
    out = run([gone, mem(TWO, second), mem(TWO, second), mem(TWO, 0), mem(TWO, 0), gone, gone,
               mem(TWO, second), mem(TWO, second)])
    assert [n for lays in out[7:] for n in lays if n != "closed"] == []


def test_a_one_page_message_shown_again_gets_its_boxes_again():
    gone = mem(ONE, 0, shown=False, stack=None)
    out = run([gone, mem(ONE, 0), mem(ONE, 0), gone, gone, mem(ONE, 0), mem(ONE, 0)])
    assert [n for lays in out[5:] for n in lays if n != "closed"] == [6]
