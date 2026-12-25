"""Tales of Destiny, Gakkou de Atta Kowai Hanashi S and Moonlight Syndrome on made-up memory and lines: a page's
layout is closed as soon as the next page starts to type, not left over it until that page is said."""
import struct

from test_scripts import ROOT, sparse, gakkou_memory, moon_data
from yomikata import reader as rd
from yomikata.bundle import bundle


def run(script, game_id, moments, data=None, picture=(320, 240)):
    """[(frame, texts, layouts, the layout up after the frame)]: an emit in the window or a closed event drops it."""
    out, up = [], None
    with rd.Reader(moments[0], platform="ps1", game_id=game_id, data=data or {}) as r:
        r.load(bundle(ROOT / script), game_id + ".lua")
        r.picture(*picture)
        r.take()
        for frame, read in enumerate(moments, 1):
            r.read = read
            r.frame(frame)
            texts, lays = [], []
            for kind, e in r.take():
                if kind == "text":
                    texts.append(e["text"])
                    if e.get("window") == "dialogue":
                        up = None                      # new text in the window: its old layout is gone
                elif kind == "layout" and e["window"] == "dialogue":
                    lays.append("closed" if e.get("closed") else f"{len(e['glyphs'])} glyphs")
                    up = None if e.get("closed") else e
            out.append((frame, texts, lays, up))
    return out


def closed_while_typing(typing):
    """Nothing said while the next page types; the page before's layout closed on its first frame, none after."""
    assert all(not texts for _, texts, _, _ in typing)
    assert typing[0][2] == ["closed"] and all(not lays for _, _, lays, _ in typing[1:])
    assert all(up is None for *_, up in typing)


# ---- Tales of Destiny ----
T_TEXT, T_READING, T_WINDOW = 0x801C1870, 0x801BEA34, 0x801BEA20


def tod(stretch: bytes, reading: int, state: int):
    return sparse({0x800B0840: struct.pack("<I", 0x0C03DFA3), 0x80161B20: struct.pack("<I", 0x0C0586CF),
                   0x80123B38: struct.pack("<I", 0x0C04A19D), T_TEXT: stretch + bytes(32),
                   T_WINDOW: struct.pack("<hhhh", 8, 160, 240, 64) + bytes(12) + struct.pack("<I", reading)
                   + bytes(2) + struct.pack("<H", state)})


def test_tod_page_one_boxes_close_as_page_two_types():
    p1, p2 = "なまえ\n「あいう」".encode("cp932"), "なまえ\n「かきくけこ」".encode("cp932")
    stretch = p1 + b"\x0c" + p2
    two = len(p1) + 1                                       # where page 2 begins
    moments = [tod(stretch, T_TEXT + len(p1), 4)]           # page 1 typed whole, waiting
    moments += [tod(stretch, T_TEXT + two + 2 * k, 3) for k in range(1, 9)]   # page 2 typing, a character a frame
    moments += [tod(stretch, 0, 3)]                         # page 2 whole
    out = run("games/ps1/SLPS-01100.lua", "SLPS-01100", moments, picture=(256, 240))
    assert out[0][1] == ["なまえ\n「あいう」"] and out[0][3]
    closed_while_typing(out[1:9])
    assert out[9][1] == ["なまえ\n「かきくけこ」"]


# ---- Gakkou de Atta Kowai Hanashi S ----
def test_gakkou_boxes_close_as_the_next_page_types():
    moments = [gakkou_memory(typed="あいう", waiting=3)]                      # a page, waiting at its end
    moments += [gakkou_memory(typed="あいう|かきくけこさしすせ", count=4 + k, waiting=0) for k in range(1, 9)]
    moments += [gakkou_memory(typed="あいう|かきくけこさしすせ", waiting=3)]
    out = run("games/ps1/SLPS-00404.lua", "SLPS-00404", moments)
    assert out[0][1] == ["あいう"] and out[0][3]
    closed_while_typing(out[1:9])
    assert out[9][1] == ["かきくけこさしすせ"]


# ---- Moonlight Syndrome ----
from test_script_ms_layout import cells, row  # noqa: E402


def moon(script: bytes, spots, state: int):
    offset = len(script) - 2
    drawn = b"".join(struct.pack("<IIhhI", 0x03000000, 0x7C808080, x, y, 0) for x, y in spots)
    return sparse({0x80017278: struct.pack("<I", 0x0C005CF9), 0x80021C74: struct.pack("<I", 0x0C009385),
                   0x8002FD3C: struct.pack("<I", 0x0C00BE00),
                   0x8008BEF0: struct.pack("<III", 0x80150000, offset, 36),
                   0x8008BF00: struct.pack("<i", state), 0x8008F0E4: bytes([0x80]), 0x8008E33C: bytes([0]),
                   0x8008F640: drawn.ljust(16 * 256, b"\0"), 0x80092F20: struct.pack("<I", len(spots)),
                   0x80150000: script + bytes(64)})


def test_moonlight_boxes_close_as_the_next_page_types():
    head = b"\x12\x34\x80\x00" + cells("きょうは")
    first = row(160, 32, 45, 57, 71)
    moments = [moon(head + b"\xFF\xFF", first, 2)]                            # page 1 at its wait (STATE 2)
    nxt = "あめあめあめ"
    def typed(k, state):
        spots = first + row(160, *[32 + 13 * i for i in range(k)])
        return moon(head + b"\xFF\xFC" + cells(nxt[:k]) + b"\xFF\xFF", spots, state)
    moments += [typed(k, 1) for k in range(1, 6)]                             # the next page types (STATE 1)
    moments.append(typed(6, 2))
    out = run("games/ps1/SLPS-01001.lua", "SLPS-01001", moments, data=moon_data())
    assert out[0][1] == ["きょうは"] and out[0][3]
    closed_while_typing(out[1:6])
    assert out[6][1] == [nxt]
