"""Dragon Quest V's layout (games/sfc/SFC-F061BF93.lua): each character boxed by the ink it adds to the window's
picture as its code leaves the queue, laid out once the message stands, where the tile map shows the picture; the
boxes move with the picture where it scrolls. Invented glyph pictures and characters."""

import os
from pathlib import Path

import pytest

np = pytest.importorskip("numpy")

from yomikata import reader as rd  # noqa: E402
from yomikata.bundle import bundle  # noqa: E402

try:
    rd.library()
except rd.ReaderUnavailable as e:        # pragma: no cover
    if os.environ.get("YOMIKATA_REQUIRE_READER"):
        raise
    pytest.skip(str(e), allow_module_level=True)

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "games/sfc/SFC-F061BF93.lua"
QUEUE, CANVAS = 0x0E4B, 0x5800
MAP, TILES, WINDOW_TILE, ACROSS, DOWN = 0x3800, 0x2000, 0x096, 26, 9
NEW_LINE, WAIT, START = 0x1000, 0x1001, 0x1003
TABLE = "0100=甲\n0101=乙\n0102=丙\n0103=「\n0104=丁\n".encode()
CODES = {"甲": 0x100, "乙": 0x101, "丙": 0x102, "「": 0x103, "丁": 0x104, "　": 0, "\n": NEW_LINE}


def glyph(seed, width):
    """An invented picture 12 high: ink in its first and last columns, the rest from `seed`."""
    rng = np.random.default_rng(seed)
    pixels = rng.random((12, width)) < 0.5
    pixels[:, 0] = pixels[:, -1] = True
    return pixels


GLYPHS = {"甲": glyph(1, 7), "乙": glyph(2, 5), "丙": glyph(3, 9), "「": glyph(4, 5), "＊": glyph(5, 7),
          "丁": glyph(6, 8)}
GLYPHS["丁"][:, 3:5] = False                             # a glyph of two strokes, two columns apart
SPACE_STEP, GAP, LINE = 12, 2, 18


class Window:
    """The window's picture as the game keeps it: ink, a pixel a bit."""

    def __init__(self):
        self.ink = np.zeros((DOWN * 8, ACROSS * 8), dtype=bool)

    def draw(self, c, x, y):
        g = GLYPHS[c]
        self.ink[y:y + 12, x:x + g.shape[1]] |= g

    def lift(self, d):
        self.ink[:-d] = self.ink[d:].copy()
        self.ink[-d:] = False

    def bytes(self):
        out = bytearray(ACROSS * DOWN * 8)
        for ty in range(DOWN):
            for tx in range(ACROSS):
                for y in range(8):
                    out[(ty * ACROSS + tx) * 8 + y] = int(np.packbits(self.ink[8 * ty + y, 8 * tx:8 * tx + 8])[0])
        return bytes(out)


def video(picture, rows=DOWN):
    """Video memory: the map shows the window at row 18, column 3 (`rows` of its tile rows), its tiles' first plane
    the picture."""
    out = bytearray(0x10000)
    for r in range(rows):
        for c in range(ACROSS):
            at = MAP + 2 * ((18 + r) * 32 + 3 + c)
            out[at:at + 2] = (0x2000 | (WINDOW_TILE + r * ACROSS + c)).to_bytes(2, "little")
    for t in range(ACROSS * DOWN):
        for y in range(8):
            at = TILES + 16 * (WINDOW_TILE + t) + 2 * y
            out[at], out[at + 1] = picture[t * 8 + y], 0xFF
    return bytes(out)


def memory(queue, picture):
    ram = bytearray(0x20000)
    codes = (list(queue) + [0] * 192)[:192]
    for i, code in enumerate(codes):
        ram[QUEUE + 2 * i:QUEUE + 2 * i + 2] = code.to_bytes(2, "little")
    ram[CANVAS:CANVAS + len(picture)] = picture
    header = b"DRAGONQU" + bytes(20) + b"\x06\x45\xF9\xBA"

    def read(address, size):
        if 0x7E0000 <= address < 0x800000:
            return bytes(ram[address - 0x7E0000:address - 0x7E0000 + size])
        if 0x00FFC0 <= address < 0x00FFC0 + len(header):
            return header[address - 0x00FFC0:address - 0x00FFC0 + size]
        return b""
    return read


def typing(message, named=False, scroll_after=None, two_at=None, wipe_at=None, still=40):
    """The frames of `message` drawn a code a frame (lines split by \\n), then standing `still` frames: ＊ and 「
    drawn by the game first unless `named` (the message then begins with a name and its own 「). The picture moves
    up a line, 2 pixels a frame, after the line `scroll_after`; the codes at index `two_at` and the next leave in one
    frame; the picture is wiped before the code at `wipe_at`."""
    codes = [CODES[c] for c in message]
    queue = [START] + codes + [WAIT, START, CODES["甲"], WAIT]
    window = Window()
    frames = [(queue[:], window.bytes())]
    queue.pop(0)                                         # the start mark leaves
    frames.append((queue[:], window.bytes()))
    x, line = 16, 0
    if not named:
        for c, at in (("＊", 0), ("「", 9)):
            window.draw(c, at, 0)
            frames.append((queue[:], window.bytes()))
    i = 0
    while i < len(message):
        c = message[i]
        if wipe_at == i:
            window = Window()
        if c == "\n":
            if scroll_after == line:
                for _ in range(LINE // 2):
                    window.lift(2)
                    frames.append((queue[:], window.bytes()))
            else:
                line += 1
            x = 16
        elif c == "　":
            x += SPACE_STEP
        else:
            window.draw(c, x, LINE * line)
            x += GLYPHS[c].shape[1] + GAP
        queue.pop(0)
        if two_at == i:
            i += 1
            c = message[i]
            window.draw(c, x, LINE * line)
            x += GLYPHS[c].shape[1] + GAP
            queue.pop(0)
        frames.append((queue[:], window.bytes()))
        i += 1
    queue.pop(0)                                         # the wait leaves
    frames.append((queue[:], window.bytes()))
    return frames + [frames[-1]] * still


def run(frames, rows=DOWN, picture=(256, 224), video_memory=True):
    """`frames`: (the queue, the window's picture) a frame each."""
    first = frames[0]
    regions = {"vram": video(first[1], rows)} if video_memory else {}
    with rd.Reader(memory(*first), platform="sfc", game_id="SFC-F061BF93", regions=regions,
                   data={"tbl": TABLE}) as r:
        r.picture(*picture)
        r.load(bundle(SCRIPT), "SFC-F061BF93.lua")
        events = []
        for frame, (queue, pic) in enumerate(frames, 1):
            r.read = memory(queue, pic)
            if video_memory:
                r.regions["vram"] = video(pic, rows)
            r.frame(frame)
            events += r.take()
    return [e for k, e in events if k == "text"], [e for k, e in events if k == "layout"]


MESSAGE = "甲乙\n丙　甲"
# 「 at 9 to 甲's ink; 甲 7 wide and its step; 乙 at a line's end, GAP past its ink; 丙 before a space, GAP past
# its ink; the space the rest of the way to 甲.
BOXES = [[33, 136, 7, 13], [40, 136, 9, 13], [49, 136, 7, 13], None,
         [40, 154, 11, 13], [51, 154, 12, 13], [63, 154, 9, 13]]


def test_each_character_is_boxed_by_the_ink_it_added():
    said, layouts = run(typing(MESSAGE))
    assert [(e["text"], e["speaker"]) for e in said] == [("「甲乙\n丙　甲", "＊")]
    assert said[0]["window"] == "message"
    assert len(layouts) == 1 and layouts[0]["glyphs"] == BOXES
    assert layouts[0]["box"] == [24, 136, 208, 72] and layouts[0]["space"] == [256, 224]


def test_a_picture_with_the_overscan_has_it_all_lower():
    said, layouts = run(typing(MESSAGE), picture=(256, 239))
    assert layouts[0]["space"] == [256, 239] and layouts[0]["box"] == [24, 143, 208, 72]
    assert layouts[0]["glyphs"] == [b and [b[0], b[1] + 7, b[2], b[3]] for b in BOXES]


def test_a_named_speakers_message_is_boxed_from_its_quote():
    said, layouts = run(typing("甲「乙", named=True))
    assert [(e["text"], e["speaker"]) for e in said] == [("「乙", "甲")]
    assert layouts[0]["glyphs"] == [[49, 136, 7, 13], [56, 136, 7, 13]]


def test_the_boxes_move_up_with_the_picture():
    said, layouts = run(typing("甲乙\n丙\n甲", scroll_after=1))
    # The first line has scrolled out of the window: its boxes are gone; the rest moved up a line.
    assert layouts[-1]["glyphs"] == [None, None, None, None, [40, 136, 11, 13], None, [40, 154, 9, 13]]


def test_the_boxes_come_back_with_the_messages_picture():
    frames = typing(MESSAGE)
    queue, stood = frames[-1]
    over = bytearray(stood)
    over[-1] = 0xFF                                      # something drawn over the window meanwhile
    said, layouts = run(frames + [(queue, bytes(over))] * 5 + [(queue, stood)] * 5)
    assert len(said) == 1
    assert [bool(e.get("closed")) for e in layouts] == [False, True, False]
    assert layouts[0]["glyphs"] == layouts[-1]["glyphs"] == BOXES


def test_characters_drawn_in_one_frame_are_told_apart_by_their_runs_of_ink():
    said, layouts = run(typing(MESSAGE, two_at=0))
    assert layouts[0]["glyphs"] == BOXES


def test_ink_in_one_frame_that_doesnt_part_or_a_wipe_leaves_no_layout():
    said, layouts = run(typing("丁\n甲"))
    assert layouts and layouts[0]["glyphs"][1][2] == 10   # 丁 alone: boxed whole, gap and all
    for frames in (typing("丁甲\n丙", two_at=0), typing(MESSAGE, wipe_at=3)):
        said, layouts = run(frames)
        assert len(said) == 1 and layouts == []


def test_a_window_the_map_doesnt_show_or_no_video_memory_has_no_layout():
    for kw in ({"rows": 0}, {"video_memory": False}):
        said, layouts = run(typing(MESSAGE), **kw)
        assert len(said) == 1 and layouts == []
