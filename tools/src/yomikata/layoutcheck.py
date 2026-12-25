"""Whether a script's layouts line up with the picture: the script is run over the snaps of one run in order, and
each box it reports is cut out of the snap's frame (docs/script-api.md, `reader.layout`; docs/harness.md).

Nothing is placed by hand: the boxes are the script's own output on those frames. A box is held against every other
box the run gives the same character: a character is drawn the same each time, so its boxes that line up show the
same picture (its ink, whatever colour the window gives it), and the picture most of them show is the character's.
A picture counts once for each place it is boxed at, not each snap that holds it: a page standing for many snaps
agrees with itself. A box lines up when it shows the picture its character shows at the most places, two or more,
and its ink isn't cut by the box's edge. A character boxed at one place only, or whose places all differ, can't be
told this way: it is counted as unsure, never as lined up. A box that is blank where its character isn't a space is a
miss, and so are all the boxes of a character whose picture at the most places has no ink away from the box's edge
(inside its outer eighth): boxes that all fall on empty ground, or all straddle two cells, agree with each other too. A box off by less than the blank a font leaves round its
ink holds the whole picture each time, and lines up: what it misses is a box cut through a character. A space's box
lines up when it is blank.

Pictures of a character that are the same but for a pixel's shift are one picture. Where a whole frame stands a pixel
off from the others (a screen that shakes), its boxes are found "1 px off", a miss, rather than taken for where the
character is; where as many frames stand one way as another, which are off can't be told, and their boxes are
unsure. Ink is what differs from the ground: the colour that, with its near shades, is half the box or more (but
its line of text's, where that is another and shows in the box too: a glyph as narrow as "!"), or else, row by
row, the colour half the row is across the box and beside it within its line of text (a window shaded from top to
bottom, not the scene past its edge). Over a picture, where neither holds, ink is the text's own colour, the one
far more common in such boxes than in the rest of their frames and than on the ground round their lines (so a
window's textured ground isn't taken for it); scenery of that very colour inside a box still makes it differ. Across
a line of text, a row's ground is the colour that with those a step from it (a ground dithered in two shades) is the
most of the row; a row the text takes most of (a stroke across the line) takes the ground of the nearest row that
agrees with most of the line's. A text's second colour, a shadow or an outline, is ink too where it passes for a
shade of a window's ground: a colour more than a step from it every pixel of which across the line touches ink of
another colour.

What comes out: for each snap, a picture with the boxes drawn (the latest text's red and blue by turns, `earlier`
ones yellow and orange, the window's box green), and a table of counts with a verdict for each screen, which holds
no game text and can go into a pull request. A snap with no frame beside it is skipped: its row says how many boxes its
layout gave that weren't judged, and the table's heading counts them. The pictures are the game's: they stay in a
scratch folder."""

from __future__ import annotations

import io
import re
import json
from collections import Counter
from dataclasses import dataclass, field
from pathlib import Path

from . import reader as rd
from .bundle import bundle
from .check import sidecars
from .run import _memory, _regions, data_files

SPACES = {" ", "　", "\n"}


@dataclass
class Box:
    char: str
    rect: tuple[float, float, float, float]
    earlier: bool
    mask: tuple | None = None       # its picture as ink or not, pixel by pixel; None where it falls off the frame
    cut: bool = False               # ink runs on across its edge
    verdict: str = ""               # "lines up", "differs", "1 px off", "unsure", "blank", "not blank", "empty",
    #                                 "off its character", "off the frame", "stacked" (over most of another's cell)
    window: object = None           # the layout's window: boxes are stacked only within one


@dataclass
class Screen:
    name: str
    frame: Path | None
    state: str = "no layout"        # "layout", "closed", "no layout", "no frame"; with --live also "not recorded"
    window_box: tuple | None = None
    space: tuple[float, float] | None = None
    boxes: list[Box] = field(default_factory=list)
    size: tuple[int, int] | None = None      # the frame's, in pixels
    unjudged: int = 0               # boxes the layout gave on a snap with no frame beside it: not judged

    def counts(self) -> dict:
        c = Counter(b.verdict for b in self.boxes)
        cut = sum(b.cut for b in self.boxes if b.verdict == "lines up")
        return {"boxes": len(self.boxes), "earlier": sum(b.earlier for b in self.boxes),
                "lines up": c["lines up"] + c["blank"] - cut, "unsure": c["unsure"],
                "misses": c["differs"] + c["1 px off"] + c["not blank"] + c["off the frame"] + c["empty"] + c["off its character"] + c["stacked"] + cut}

    def verdict(self) -> str:
        if self.state == "no frame" and self.unjudged:
            return f"no frame, {self.unjudged} box" + ("" if self.unjudged == 1 else "es") + " not judged"
        if self.state != "layout":
            return self.state
        c = self.counts()
        if not c["boxes"]:
            return "no boxes"
        if c["misses"] and c["misses"] == sum(b.verdict == "1 px off" for b in self.boxes):
            return f"{c['misses']} a pixel off"
        if c["misses"]:
            return f"{c['misses']} miss" + ("" if c["misses"] == 1 else "es")
        if not c["lines up"]:
            return "unsure"
        return "lines up" if not c["unsure"] else "lines up, some unsure"


def _picture(path: Path):
    from PIL import Image
    return Image.open(path).convert("RGB")


NEAR = 40           # how far apart two colours may be (in any of red, green, blue) and still be one ground
SAME = 8            # how far a pixel may be from the text's colour and still be the text, over a picture
STANDS = 200        # how many times as common inside boxes as out a text's second colour (a word picked out) is:
                    # those met stand out 737 times or more, scenery seen through a window up to 65


def _pixels(image, rect, space) -> tuple | None:
    """The box's corners in the frame's pixels, or None where it falls off the frame."""
    sx, sy = image.width / space[0], image.height / space[1]
    x0, y0 = round(rect[0] * sx), round(rect[1] * sy)
    x1, y1 = round((rect[0] + rect[2]) * sx), round((rect[1] + rect[3]) * sy)
    if x0 < 0 or y0 < 0 or x1 > image.width or y1 > image.height or x1 <= x0 or y1 <= y0:
        return None
    return x0, y0, x1, y1


def _row_ground(pixels, width, y, x0, x1, line: tuple | None = None) -> tuple[tuple, bool]:
    """The colour a pixel row shows most across the box and three boxes' width either side, and whether it is half
    that stretch or more (a window's ground, even one shaded from top to bottom) rather than a picture's. Where the
    box's line of text is given (its first box's left and last box's right), the stretch keeps to it: a box at a
    line's end isn't judged by the scenery past the window's edge."""
    reach = 3 * (x1 - x0)
    left, right = max(0, x0 - reach), min(width, x1 + reach)
    if line is not None:
        left, right = min(x0, max(left, line[0])), max(x1, min(right, line[1]))
    row = Counter(pixels[u, y] for u in range(left, right))
    (colour, most), = row.most_common(1)
    return colour, 2 * most >= sum(row.values())


def _near(colours: Counter, colour: tuple) -> int:
    """How many of `colours` are `colour` or near it: a ground and its shades."""
    return sum(n for c, n in colours.items() if max(abs(a - b) for a, b in zip(c, colour)) <= NEAR)


def _lines(corners: list) -> dict:
    """Each line of boxes (by its top and bottom in the frame's pixels): its first box's left and last box's right."""
    out = {}
    for x0, y0, x1, y1 in corners:
        a, b = out.get((y0, y1), (x0, x1))
        out[(y0, y1)] = (min(a, x0), max(b, x1))
    return out


def text_colour(frames) -> tuple | None:
    """The text's colour that stands out most (text_colours, below), or None."""
    found = text_colours(frames)
    return found[0] if found else None


def text_colours(frames) -> list:
    """For boxes over a picture rather than a window (no colour is half the box, nor half its pixel rows across the
    box and three boxes' width either side): the colour the text is drawn in, found as the colour far more common
    inside such boxes than in the rest of their frames, and than on the ground round their lines (the rows between
    and about them, across them, that no box takes in): a window's ground of many colours, a texture, is as common
    there as in the boxes and the text is not. `frames` are (image, [rect, …], space). None where no colour stands
    out so. The most common first, then the text's other colours (a word picked out), each STANDS times as common
    inside as out or more. Never a colour whose shades (SAME) make a quarter of the ground round the lines."""
    inside, outside, around = Counter(), Counter(), Counter()
    for image, rects, space in frames:
        pixels = image.load()
        within = Counter()
        corners_all = [c for c in (_pixels(image, rect, space) for rect in rects) if c is not None]
        lines = _lines(corners_all)
        for corners in corners_all:
            x0, y0, x1, y1 = corners
            box = Counter(pixels[x, y] for x in range(x0, x1) for y in range(y0, y1))
            within.update(box)
            if 2 * box.most_common(1)[0][1] >= (x1 - x0) * (y1 - y0):
                continue                                    # a plain ground
            if 2 * sum(_row_ground(pixels, image.width, y, x0, x1, lines[(y0, y1)])[1]
                       for y in range(y0, y1)) >= y1 - y0:
                continue                                    # a shaded window: its rows have grounds
            inside.update(box)
        if within:
            outside.update(Counter({c: n for n, c in image.getcolors(1 << 24)}) - within)
            around.update(_around(pixels, image, corners_all))
    if not inside:
        return []
    rate = sum(outside.values()) / max(1, sum(inside.values()))
    near = sum(around.values()) / max(1, sum(inside.values()))
    standing = [(n, c) for c, n in inside.items() if n >= 4 * (outside[c] / max(rate, 1e-9) + 1)
                and (not around or n >= 4 * (around[c] / max(near, 1e-9) + 1))]
    # A colour that, with the shades taken as it (SAME), is a good part of the ground round the lines is that
    # ground, not the text: a glyph's dark edge over a black window would make every box's border ink.
    ground = sum(around.values())
    if ground:
        def grounded(c):
            return 4 * sum(n for g, n in around.items() if max(abs(a - b) for a, b in zip(g, c)) <= SAME) >= ground
        standing = [(n, c) for n, c in standing if not grounded(c)]
    standing.sort(reverse=True)
    if not standing:
        return []

    def strength(c):        # how much more common inside such boxes than in the rest of their frames and round them
        return min(inside[c] / (outside[c] / max(rate, 1e-9) + 1),
                   inside[c] / (around[c] / max(near, 1e-9) + 1) if around else inside[c])
    # The text's other colours stand out far more than scenery that happens to fall in boxes more than out.
    return [standing[0][1]] + [c for _, c in standing[1:] if strength(c) >= STANDS]


def _around(pixels, image, corners) -> Counter:
    """The colours of the ground round a frame's lines of boxes: across the boxes, from half a box's height above
    the first to half one below the last, the pixels no box takes in."""
    if not corners:
        return Counter()
    tall = max(y1 - y0 for _, y0, _, y1 in corners)
    left, right = min(c[0] for c in corners), max(c[2] for c in corners)
    top = max(0, min(c[1] for c in corners) - tall // 2)
    bottom = min(image.height, max(c[3] for c in corners) + tall // 2)
    taken = set()
    for x0, y0, x1, y1 in corners:
        taken.update((x, y) for x in range(x0, x1) for y in range(y0, y1))
    return Counter(pixels[x, y] for y in range(top, bottom) for x in range(left, right) if (x, y) not in taken)


def _line_ground(pixels, line: tuple, y0: int, y1: int) -> tuple | None:
    """The ground a line of text shows over rows y0 to y1 - 1: the colour that, with its shades, is half the line."""
    across = Counter(pixels[x, y] for x in range(line[0], line[1]) for y in range(y0, y1))
    (ground, _), = across.most_common(1)
    return ground if 2 * _near(across, ground) >= sum(across.values()) else None


def _far(a: tuple, b: tuple) -> bool:
    return max(abs(p - q) for p, q in zip(a, b)) > NEAR


def _line_rows(pixels, width, line: tuple, y0: int, y1: int) -> dict:
    """Each pixel row's ground across a line of text, and whether it is a window's: the line's ground where one
    colour and its shades are half the line; else, row by row, the colour that with the colours a step from it
    (SAME) takes the most of the row across the line (a ground dithered in two shades), a window's where that is half
    the row. A window's row that its text takes most of (a stroke drawn
    across the line) shows another ground than most of the line's rows do: it, and a row with no ground half of it,
    takes the ground of the nearest row that agrees with most, a shade or two away in a window shaded from top to
    bottom. A line with no window's row (over a picture, or a textured ground) keeps the rows' own grounds."""
    whole = _line_ground(pixels, line, y0, y1)
    if whole is not None:
        return {y: (whole, True) for y in range(y0, y1)}
    def shades(row, colour):        # a dithered ground's two shades are a step apart
        return sum(n for c, n in row.items() if max(abs(a - b) for a, b in zip(c, colour)) <= SAME)
    rows = {}
    for y in range(y0, y1):
        row = Counter(pixels[x, y] for x in range(line[0], line[1]))
        ground = max(row, key=lambda c: (shades(row, c), row[c], c))
        rows[y] = (ground, 2 * shades(row, ground) >= sum(row.values()))
    window = [y for y in rows if rows[y][1]]
    agreed = [y for y in window
              if 2 * sum(not _far(rows[y][0], rows[w][0]) for w in window) > len(window)]
    if not agreed:
        return {y: _row_ground(pixels, width, y, line[0], line[1], line) for y in range(y0, y1)}
    return {y: rows[y] if y in agreed else rows[min(agreed, key=lambda w: (abs(w - y), w))] for y in rows}


def _second_tone(pixels, line: tuple, y0: int, y1: int, rows: dict) -> set:
    """A text's second colour (a shadow or an outline), which may be near enough a window's ground to pass for a
    shade of it where the ground is a shade lighter or darker: a colour more than a step (SAME) from the row's
    ground, every pixel of which across the line touches ink of another colour (a pixel far from its row's ground),
    on a window's rows. A ground's own shades show away from the text too, or are a step from it (a dither's)."""
    def inked(x, y):
        return rows[y][1] and _far(pixels[x, y], rows[y][0])
    seen, alone = Counter(), set()
    for y in range(y0, y1):
        if not rows[y][1]:
            continue
        for x in range(line[0], line[1]):
            c = pixels[x, y]
            if max(abs(a - b) for a, b in zip(c, rows[y][0])) <= SAME:
                continue                    # the ground or a shade a step from it, as a dither's
            seen[c] += 1
            if c not in alone and not any(inked(u, v) and pixels[u, v] != c for v in (y - 1, y, y + 1)
                                          for u in (x - 1, x, x + 1) if y0 <= v < y1 and line[0] <= u < line[1]):
                alone.add(c)
    return {c for c, n in seen.items() if n >= 2 and c not in alone}


def _cut_out(image, rect, space, colour: tuple | None = None, line: tuple | None = None,
             lines: dict | None = None, text: tuple = (), bleed: int = 0,
             others: tuple = ()) -> tuple[tuple | None, bool]:
    """The box's picture as ink or not, and whether ink runs on past its edge. The ground is the colour that, with the
    colours near it, is half the box or more, or else (a box denser than its ground) half its line of text, where
    that is given; where the line's is another colour and shows in the box too, the line's (a glyph so narrow its ink
    is half the box, such as "!"); in a box with neither (a window shaded from top to bottom) it is taken a pixel row at a time, the
    colour the row shows most across the box and three boxes' width either side, kept to the box's line of text.
    With `bleed` (a font whose shadow or outline runs past its pen's cell into the next, in `space`'s pixels): the
    picture is the box's that far in from each side (a neighbour's shadow left out), and ink is cut where it runs on
    past the box grown that far, but not where it runs into `others` (the screen's other boxes, in the frame's
    pixels: there it is the neighbour's). Between boxes side by side the cut test then tells nothing, so a box put
    across two cells is told by its picture differing from the same character's elsewhere, as its neighbours
    change."""
    sx, sy = image.width / space[0], image.height / space[1]
    x0, y0 = round(rect[0] * sx), round(rect[1] * sy)
    x1, y1 = round((rect[0] + rect[2]) * sx), round((rect[1] + rect[3]) * sy)
    if x0 < 0 or y0 < 0 or x1 > image.width or y1 > image.height or x1 <= x0 or y1 <= y0:
        return None, False
    pixels = image.load()
    grounds = {}
    colours = Counter(pixels[x, y] for x in range(x0, x1) for y in range(y0, y1))
    (whole, _), = colours.most_common(1)
    plain = 2 * _near(colours, whole) >= (x1 - x0) * (y1 - y0)   # a colour and its shades half the box: the ground
    # A window the scene shows through: the text's own colours (found over the run where the scene behind is busy,
    # drawn whole over whatever is behind) are in the box. Its ground is the scene, a different one each time, and
    # flat bands of it can be half the box with a band far from them beside: ink is the text's colours. (Over a
    # window of its own, opaque, no text colours are found, so this never applies.)
    see_through = bool(text) and sum(
        n for c, n in colours.items() if any(max(abs(a - b) for a, b in zip(c, t)) <= SAME for t in text)) >= 2
    if line is not None and (not plain or len(colours) > 1):
        # A box denser than its ground (a kanji), or one its ink is half of (a glyph as narrow as "!"): the ground its
        # line of text shows, where one colour and its shades are half the line; for the narrow glyph, only where that
        # ground shows in the box too and isn't the box's own colour (a box on a cell of its own keeps its own).
        key = (line, y0, y1)        # one line's ground, worked out once for its boxes where `lines` keeps it
        ground = lines[key] if lines is not None and key in lines else _line_ground(pixels, line, y0, y1)
        if lines is not None:
            lines[key] = ground
        if ground is not None:
            if not plain:
                whole, plain = ground, True
            elif _near(Counter({whole: 1}), ground) == 0 and _near(colours, ground):
                whole = ground

    rows, tone = None, set()
    if line is not None:
        # The line's rows (a window's row its text takes most of takes a near row's ground) and its text's second
        # colour, worked out once for the line's boxes where `lines` keeps them.
        key = ("rows", line, y0, y1)
        if lines is not None and key in lines:
            rows, tone = lines[key]
        else:
            rows = _line_rows(pixels, image.width, line, y0, y1)
            tone = _second_tone(pixels, line, y0, y1, rows)
            if lines is not None:
                lines[key] = rows, tone

    def ink(x, y):
        if see_through:
            return any(max(abs(a - b) for a, b in zip(pixels[x, y], t)) <= SAME for t in text)
        if y not in grounds:
            grounds[y] = (whole, True) if plain else _row_ground(pixels, image.width, y, x0, x1, line)
            if rows is not None and y in rows and rows[y][1]:
                grounds[y] = rows[y]
        if colour is not None and not grounds[y][1]:    # a row of a picture, not of a window: ink is the text's colour
            return max(abs(a - b) for a, b in zip(pixels[x, y], colour)) <= SAME
        return _far(pixels[x, y], grounds[y][0]) or pixels[x, y] in tone
    bx, by = round(bleed * sx), round(bleed * sy)
    if 2 * bx >= x1 - x0 or 2 * by >= y1 - y0:
        bx = by = 0
    mask = tuple(tuple(ink(x, y) for x in range(x0 + bx, x1 - bx)) for y in range(y0 + by, y1 - by))
    # The edges tested: the box's own, or with a bleed the box grown by it (kept to the frame).
    ex0, ey0 = max(0, x0 - bx), max(0, y0 - by)
    ex1, ey1 = min(image.width, x1 + bx), min(image.height, y1 + by)

    def mine(x, y):     # not inside another box: a neighbour's ink past the edge is the neighbour's
        return not any(o[0] <= x < o[2] and o[1] <= y < o[3] for o in others)

    cut = False
    # Ink on an edge with the same colour just past it, on two of that edge's pixels or more.
    for edge, (dx, dy) in (([(x, ey0) for x in range(ex0, ex1)], (0, -1)),
                           ([(x, ey1 - 1) for x in range(ex0, ex1)], (0, 1)),
                           ([(ex0, y) for y in range(ey0, ey1)], (-1, 0)),
                           ([(ex1 - 1, y) for y in range(ey0, ey1)], (1, 0))):
        runs = sum(1 for x, y in edge if 0 <= x + dx < image.width and 0 <= y + dy < image.height
                   and (not (bx or by) or (mine(x, y) and mine(x + dx, y + dy)))
                   and ink(x, y) and pixels[x + dx, y + dy] == pixels[x, y])
        cut = cut or runs >= 2
    return mask, cut


def run_sequence(script: Path, snaps: list[Path], *, rom: bytes | None = None, hold: int = 40,
                 platform: str | None = None) -> list[Screen]:
    """The script over the snaps in the order of their frames, each held for the frames to the next (at most
    `hold`), and the layouts it has given once a snap's frames have run: what the snap's picture shows."""
    snaps = sorted(snaps, key=lambda p: (sidecars(p)[0].get("frame", 0), p.name))
    source = bundle(script).encode("utf-8")
    current = {"read": None}
    screens, texts, layouts = [], {}, {}
    reader = None
    try:
        for n, path in enumerate(snaps):
            read, plat, meta = _memory(script, path, platform, None, rom)
            current["read"] = read
            if reader is None:
                reader = rd.Reader(lambda a, s: current["read"](a, s), platform=plat,
                                   game_id=meta.get("id") or script.stem, regions=_regions(path),
                                   data=data_files(script))
                _, picture = sidecars(path)
                if picture:
                    reader.picture(*_picture(picture).size)
                reader.load(source, script.name)
            else:
                reader.regions = _regions(path)
            _, picture = sidecars(path)
            if picture:
                # As a host does: the picture's size as the core gives it, before the frames that show it.
                reader.picture(*_picture(picture).size)
            frame = meta.get("frame", n)
            following = sidecars(snaps[n + 1])[0].get("frame", frame + 1) if n + 1 < len(snaps) else frame + hold
            for tick in range(max(1, min(following - frame, hold))):
                reader.frame(frame + tick)
                for kind, event in reader.take():
                    if kind == "text":
                        texts[event["seq"]] = event["text"]
                        if event.get("window") in layouts and not layouts[event["window"]].get("closed"):
                            layouts.pop(event["window"])
                    elif kind == "layout":
                        layouts[event["window"]] = event
            shown = [{**e, "text": texts.get(e["seq"], ""),
                      "earlier": [{**x, "text": texts.get(x["seq"], "")} for x in e.get("earlier", [])]}
                     for e in layouts.values() if not e.get("closed")]
            screens.append(_screen(path, shown, bool(layouts)))
    finally:
        if reader is not None:
            reader.close()
    return screens


def _screen(path: Path, shown: list[dict], seen: bool) -> Screen:
    """A snap's screen with the layouts open on it (each with its `text`, and `earlier` pages' texts): their boxes
    to judge against its picture. `seen`: whether a layout has been given at all (else "no layout")."""
    _, picture = sidecars(path)
    screen = Screen(path.name.split(".")[0], picture)
    if picture:
        screen.size = _picture(picture).size
    if not picture:
        screen.state = "no frame"
    elif shown:
        screen.state = "layout"
    elif seen:
        screen.state = "closed"
    for event in shown:
        screen.space = tuple(event["space"])
        screen.window_box = tuple(event["box"]) if event.get("box") else None
        for text, glyphs, earlier in [(event.get("text", ""), event.get("glyphs", []), False),
                                      *[(e.get("text", ""), e.get("glyphs", []), True)
                                        for e in event.get("earlier", [])]]:
            for char, rect in zip(text, glyphs):
                if rect and picture:
                    screen.boxes.append(Box(char, tuple(rect), earlier, window=event.get("window")))
                elif rect:
                    screen.unjudged += 1        # no frame to cut it from
    return screen


def recorded(snaps: list[Path]) -> list[Screen]:
    """The layouts the harness kept in each snap's .json (`layouts`: what the script had open as the snap was
    taken, each with the text it boxes), in the order of their frames, the script not run again. A snap taken with
    no script loaded, or by a harness from before snaps kept them, is "not recorded"."""
    snaps = sorted(snaps, key=lambda p: (sidecars(p)[0].get("frame", 0), p.name))
    screens, seen = [], False
    for path in snaps:
        meta, _ = sidecars(path)
        if "layouts" not in meta:
            screen = _screen(path, [], False)
            if screen.state != "no frame":
                screen.state = "not recorded"
            screens.append(screen)
            continue
        shown = [e for e in meta["layouts"] if e.get("space") and e.get("glyphs") is not None]
        seen = seen or bool(shown)
        screens.append(_screen(path, shown, seen))
    return screens


def centred(mask: tuple) -> bool:
    """Whether a picture has ink inside its outer eighth: a character drawn in the box, not one beside it."""
    h, w = len(mask), len(mask[0])
    y0, x0 = h // 8, w // 8
    return any(mask[y][x] for y in range(y0, h - y0) for x in range(x0, w - x0))


SHIFTS = sorted(((dx, dy) for dy in (-1, 0, 1) for dx in (-1, 0, 1)), key=lambda d: (abs(d[0]) + abs(d[1]), d))


def _matches(base: tuple, mask: tuple, dx: int, dy: int) -> bool:
    """Whether `mask` is `base` moved by dx, dy where both have the pixels: the row or column the move takes past
    the box's edge, or brings in from beyond it, isn't held against it, so long as most of the ink stays."""
    h, w = len(base), len(base[0])
    kept = 0
    for y in range(max(0, dy), h + min(0, dy)):
        for x in range(max(0, dx), w + min(0, dx)):
            if mask[y][x] != base[y - dy][x - dx]:
                return False
            kept += mask[y][x]
    return kept > 0 and 4 * kept >= 3 * sum(map(sum, base))


def _offset(base: tuple, mask: tuple) -> tuple | None:
    """How far `mask` shows `base`'s picture from where `base` shows it (a pixel at most each way), or None."""
    if len(base) != len(mask) or len(base[0]) != len(mask[0]):
        return None
    if base == mask:
        return (0, 0)
    for d in SHIFTS[1:]:
        if _matches(base, mask, *d):
            return d
    return None


def _most(counter: Counter) -> tuple:
    """The most common shift, (0, 0) where it ties for most."""
    top = max(counter.values())
    return (0, 0) if counter.get((0, 0)) == top else max(counter, key=counter.get)


def judge(screens: list[Screen], bleed: int = 0) -> None:
    """Cuts each box out of its frame and holds it against the others of its character. A character's pictures
    that are the same but for a pixel's shift are one picture; where a whole frame stands a pixel off from the
    others (a screen that shakes), its boxes are found a pixel off rather than taken for where the character is."""
    by_char: dict[str, list[list]] = {}            # a character's pictures: [mask, places, [(box, screen, shift)]]
    images = {n: _picture(screen.frame) for n, screen in enumerate(screens) if screen.boxes and screen.frame}
    found = text_colours([(images[n], [box.rect for box in screen.boxes if box.char not in SPACES], screen.space)
                          for n, screen in enumerate(screens) if n in images])
    colour = found[0] if found else None
    for n, screen in enumerate(screens):
        if n not in images:
            continue
        image = images[n]
        lines = _lines([c for c in (_pixels(image, box.rect, screen.space) for box in screen.boxes) if c is not None])
        grounds = {}
        rects = [_pixels(image, box.rect, screen.space) for box in screen.boxes] if bleed else []
        for k, box in enumerate(screen.boxes):
            corners = _pixels(image, box.rect, screen.space)
            line = lines[(corners[1], corners[3])] if corners else None
            others = tuple(r for j, r in enumerate(rects) if j != k and r is not None)
            box.mask, box.cut = _cut_out(image, box.rect, screen.space, colour, line, grounds, tuple(found),
                                         bleed, others)
            if box.mask is None or box.char in SPACES or not any(any(row) for row in box.mask):
                continue
            pictures = by_char.setdefault(box.char, [])
            for picture in pictures:
                d = _offset(picture[0], box.mask)
                if d is not None:
                    picture[1].add(box.rect)
                    picture[2].append((box, n, d))
                    break
            else:
                pictures.append([box.mask, {box.rect}, [(box, n, (0, 0))]])
    main = {char: max(pictures, key=lambda p: len(p[1])) for char, pictures in by_char.items()}
    # Each frame's shift and each character's own, from one another: a frame's is what most of its characters
    # show, a character's what most of its places show once their frames' shifts are taken off.
    frame_shift = {n: (0, 0) for n in range(len(screens))}
    char_shift = {char: (0, 0) for char in main}
    for _ in range(3):
        per_frame: dict[int, Counter] = {}
        for char, picture in main.items():
            if len(picture[1]) < 2:
                continue                            # boxed at one place: it tells nothing of a frame's shift
            for box, n, d in picture[2]:
                per_frame.setdefault(n, Counter())[(d[0] - char_shift[char][0], d[1] - char_shift[char][1])] += 1
        frame_shift.update({n: _most(c) for n, c in per_frame.items()})
        overall = _most(Counter(frame_shift[n] for n in per_frame)) if per_frame else (0, 0)
        frame_shift = {n: (f[0] - overall[0], f[1] - overall[1]) for n, f in frame_shift.items()}
        for char, picture in main.items():
            char_shift[char] = _most(Counter((d[0] - frame_shift[n][0], d[1] - frame_shift[n][1])
                                             for box, n, d in picture[2]))
    # Where as many frames stand one way as another, which of them is off can't be told: their boxes are unsure.
    ways = Counter(frame_shift[n] for n in per_frame)
    top = max(ways.values(), default=0)
    tied = {d for d, k in ways.items() if k == top} if sum(k == top for k in ways.values()) > 1 else set()
    off = {}
    frame_of = {}
    for char, picture in main.items():
        for box, n, d in picture[2]:
            off[id(box)] = (d[0] - char_shift[char][0], d[1] - char_shift[char][1])
            frame_of[id(box)] = frame_shift[n]
    for screen in screens:
        # Two boxes of one window over most of the same cell: one of them is on another character's. Two characters
        # side by side given the very same cell, two different ones, are one sign the game draws in one cell
        # (Devil Survivor's ！？); the same character twice there is still a wrong layout.
        inked = [(k, b) for k, b in enumerate(screen.boxes) if b.char not in SPACES]
        stacked = set()
        for i, (ka, a) in enumerate(inked):
            for kb, b in inked[i + 1:]:
                if a.window != b.window or (kb == ka + 1 and a.rect == b.rect and a.char != b.char):
                    continue
                w = min(a.rect[0] + a.rect[2], b.rect[0] + b.rect[2]) - max(a.rect[0], b.rect[0])
                h = min(a.rect[1] + a.rect[3], b.rect[1] + b.rect[3]) - max(a.rect[1], b.rect[1])
                if w > 0 and h > 0 and 2 * w * h > min(a.rect[2] * a.rect[3], b.rect[2] * b.rect[3]):
                    stacked.update((id(a), id(b)))
        for box in screen.boxes:
            if id(box) in stacked:
                box.verdict = "stacked"
            elif box.mask is None:
                box.verdict = "off the frame"
            elif box.char in SPACES:
                box.verdict = "blank" if not any(any(row) for row in box.mask) else "not blank"
            elif not any(any(row) for row in box.mask):
                box.verdict = "empty"
            else:
                places = sorted((len(p[1]) for p in by_char[box.char]), reverse=True)
                if not centred(main[box.char][0]):
                    box.verdict = "off its character"
                elif places[0] < 2 or places[1:2] == places[:1]:
                    box.verdict = "unsure"
                elif id(box) not in off:
                    box.verdict = "differs"
                elif frame_of[id(box)] in tied:
                    box.verdict = "unsure"
                elif off[id(box)] == (0, 0):
                    box.verdict = "lines up"
                else:
                    box.verdict = "1 px off" if max(map(abs, off[id(box)])) == 1 else "differs"


def table(screens: list[Screen]) -> str:
    """The counts and the verdict for each screen, as a Markdown table: no game text."""
    rows = ["| Screen | Layout | Boxes | Of them earlier | Line up | Unsure | Misses | Verdict |",
            "|---|---|---|---|---|---|---|---|"]
    frames = Counter(s.size for s in screens if s.size)
    spaces = Counter(s.space for s in screens if s.space)
    head = ("Frames " + ", ".join(f"{w} × {h} ({n})" for (w, h), n in sorted(frames.items())) +
            "; space " + (", ".join(f"{w:g} × {h:g} ({n})" for (w, h), n in sorted(spaces.items())) or "none") +
            ". A box is drawn at its place in space scaled to the frame's size, the frame's top left at space's 0, 0.")
    frameless = [s for s in screens if s.state == "no frame"]
    if frameless:
        head += (f" {len(frameless)} snap" + (" has" if len(frameless) == 1 else "s have") +
                 " no frame beside " + ("it" if len(frameless) == 1 else "them") + ": " +
                 f"{sum(s.unjudged for s in frameless)} boxes their layouts gave are not judged, nor counted below.")
    rows.insert(0, head + "\n")
    total = Counter()
    for screen in screens:
        c = screen.counts()
        total.update(c)
        rows.append(f"| {screen.name} | {screen.state} | {c['boxes']} | {c['earlier']} | {c['lines up']} | "
                    f"{c['unsure']} | {c['misses']} | {screen.verdict()} |")
    verdicts = Counter(s.verdict() for s in screens)
    rows.append(f"| **all {len(screens)}** | | {total['boxes']} | {total['earlier']} | {total['lines up']} | "
                f"{total['unsure']} | {total['misses']} | " + ", ".join(f"{k} {v}" for k, v in sorted(verdicts.items())) + " |")
    return "\n".join(rows) + "\n"


def draw(screen: Screen, scale: int = 3):
    """The frame with the boxes drawn over it, `scale` times its size."""
    from PIL import ImageDraw
    image = _picture(screen.frame)
    image = image.resize((image.width * scale, image.height * scale), 0)
    if not screen.space:
        return image
    sx, sy = image.width / screen.space[0], image.height / screen.space[1]
    pen = ImageDraw.Draw(image)

    def rectangle(rect, colour):
        x, y, w, h = rect
        pen.rectangle((round(x * sx), round(y * sy), round((x + w) * sx) - 1, round((y + h) * sy) - 1), outline=colour)
    if screen.window_box:
        rectangle(screen.window_box, (0, 255, 0))
    for n, box in enumerate(b for b in screen.boxes if b.char not in SPACES):
        colours = ((255, 255, 0), (255, 140, 0)) if box.earlier else ((255, 0, 0), (0, 170, 255))
        rectangle(box.rect, (255, 0, 255) if box.verdict in ("differs", "1 px off", "off the frame") else colours[n % 2])
    return image


BLEED_LINE = re.compile(r"^-- layout-check: bleed (\d+)\s*$", re.M)


def script_bleed(script: Path) -> int:
    """The bleed a script's own line gives (`-- layout-check: bleed N`: its font's shadow or outline runs N pixels
    past the pen's cell, in its layouts' space), or 0."""
    try:
        found = BLEED_LINE.search(script.read_text(encoding="utf-8"))
    except OSError:
        return 0
    return int(found.group(1)) if found else 0


def check(script: Path, snaps: list[Path], out: Path | None = None, live: bool = False, bleed: int | None = None,
          **options) -> list[Screen]:
    """Runs (with `live`, reads the layouts the snaps kept instead), judges, and with `out` writes the pictures,
    table.md and screens.json there. `bleed`: as judge's; by default the script's own line's (script_bleed)."""
    screens = recorded(snaps) if live else run_sequence(script, snaps, **options)
    judge(screens, script_bleed(script) if bleed is None else bleed)
    if out is not None:
        out.mkdir(parents=True, exist_ok=True)
        for screen in screens:
            if screen.frame is not None and screen.state == "layout":
                buffer = io.BytesIO()
                draw(screen).save(buffer, "PNG")
                (out / f"{screen.name}.png").write_bytes(buffer.getvalue())
        (out / "table.md").write_text(table(screens), encoding="utf-8")
        (out / "screens.json").write_text(json.dumps(
            [{"screen": s.name, "state": s.state, **s.counts(), "unjudged": s.unjudged, "verdict": s.verdict(),
              "misses": [{"rect": b.rect, "earlier": b.earlier, "verdict": b.verdict, "cut": b.cut}
                         for b in s.boxes if b.verdict in ("differs", "1 px off", "not blank", "off the frame", "empty",
                                                           "off its character", "stacked") or
                         (b.cut and b.verdict == "lines up")]} for s in screens], indent=1), encoding="utf-8")
    return screens
