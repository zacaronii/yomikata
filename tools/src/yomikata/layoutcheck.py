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

What comes out: for each snap, a picture with the boxes drawn (the latest text's red and blue by turns, `earlier`
ones yellow and orange, the window's box green), and a table of counts with a verdict for each screen, which holds
no game text and can go into a pull request. The pictures are the game's: they stay in a scratch folder."""

from __future__ import annotations

import io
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
    verdict: str = ""               # "lines up", "differs", "unsure", "blank", "not blank", "empty", "off its character",
    #                                 "off the frame"


@dataclass
class Screen:
    name: str
    frame: Path | None
    state: str = "no layout"        # "layout", "closed", "no layout", "no frame"
    window_box: tuple | None = None
    space: tuple[float, float] | None = None
    boxes: list[Box] = field(default_factory=list)
    size: tuple[int, int] | None = None      # the frame's, in pixels

    def counts(self) -> dict:
        c = Counter(b.verdict for b in self.boxes)
        cut = sum(b.cut for b in self.boxes if b.verdict == "lines up")
        return {"boxes": len(self.boxes), "earlier": sum(b.earlier for b in self.boxes),
                "lines up": c["lines up"] + c["blank"] - cut, "unsure": c["unsure"],
                "misses": c["differs"] + c["not blank"] + c["off the frame"] + c["empty"] + c["off its character"] + cut}

    def verdict(self) -> str:
        if self.state != "layout":
            return self.state
        c = self.counts()
        if not c["boxes"]:
            return "no boxes"
        if c["misses"]:
            return f"{c['misses']} miss" + ("" if c["misses"] == 1 else "es")
        if not c["lines up"]:
            return "unsure"
        return "lines up" if not c["unsure"] else "lines up, some unsure"


def _picture(path: Path):
    from PIL import Image
    return Image.open(path).convert("RGB")


NEAR = 40           # how far apart two colours may be (in any of red, green, blue) and still be one ground


def _cut_out(image, rect, space) -> tuple[tuple | None, bool]:
    """The box's picture as ink or not, and whether ink runs on past its edge. The ground is the colour that is half
    the box or more, and colours near it; in a box with no such colour (a window shaded from top to bottom) it is
    taken a pixel row at a time, the colour the row shows most across the box and three boxes' width either side."""
    sx, sy = image.width / space[0], image.height / space[1]
    x0, y0 = round(rect[0] * sx), round(rect[1] * sy)
    x1, y1 = round((rect[0] + rect[2]) * sx), round((rect[1] + rect[3]) * sy)
    if x0 < 0 or y0 < 0 or x1 > image.width or y1 > image.height or x1 <= x0 or y1 <= y0:
        return None, False
    pixels = image.load()
    reach = 3 * (x1 - x0)
    grounds = {}
    (whole, most), = Counter(pixels[x, y] for x in range(x0, x1) for y in range(y0, y1)).most_common(1)
    plain = 2 * most >= (x1 - x0) * (y1 - y0)       # one colour is half the box or more: the ground

    def ink(x, y):
        if y not in grounds:
            row = Counter(pixels[u, y] for u in range(max(0, x0 - reach), min(image.width, x1 + reach)))
            grounds[y] = whole if plain else row.most_common(1)[0][0]
        return max(abs(a - b) for a, b in zip(pixels[x, y], grounds[y])) > NEAR
    mask = tuple(tuple(ink(x, y) for x in range(x0, x1)) for y in range(y0, y1))
    cut = False
    # Ink on an edge with the same colour just past it, on two of that edge's pixels or more.
    for edge, (dx, dy) in (([(x, y0) for x in range(x0, x1)], (0, -1)), ([(x, y1 - 1) for x in range(x0, x1)], (0, 1)),
                           ([(x0, y) for y in range(y0, y1)], (-1, 0)), ([(x1 - 1, y) for y in range(y0, y1)], (1, 0))):
        runs = sum(1 for x, y in edge if 0 <= x + dx < image.width and 0 <= y + dy < image.height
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
            _, picture = sidecars(path)
            screen = Screen(path.name.split(".")[0], picture)
            if picture:
                screen.size = _picture(picture).size
            shown = [e for e in layouts.values() if not e.get("closed")]
            if not picture:
                screen.state = "no frame"
            elif shown:
                screen.state = "layout"
            elif layouts:
                screen.state = "closed"
            for event in shown:
                screen.space = tuple(event["space"])
                screen.window_box = tuple(event["box"]) if event.get("box") else None
                for text, glyphs, earlier in [(texts.get(event["seq"], ""), event["glyphs"], False),
                                              *[(texts.get(e["seq"], ""), e["glyphs"], True)
                                                for e in event.get("earlier", [])]]:
                    for char, rect in zip(text, glyphs):
                        if rect:
                            screen.boxes.append(Box(char, tuple(rect), earlier))
            screens.append(screen)
    finally:
        if reader is not None:
            reader.close()
    return screens


def centred(mask: tuple) -> bool:
    """Whether a picture has ink inside its outer eighth: a character drawn in the box, not one beside it."""
    h, w = len(mask), len(mask[0])
    y0, x0 = h // 8, w // 8
    return any(mask[y][x] for y in range(y0, h - y0) for x in range(x0, w - x0))


def judge(screens: list[Screen]) -> None:
    """Cuts each box out of its frame and holds it against the others of its character."""
    by_char: dict[str, dict[tuple, set]] = {}
    for screen in screens:
        if not screen.boxes:
            continue
        image = _picture(screen.frame)
        for box in screen.boxes:
            box.mask, box.cut = _cut_out(image, box.rect, screen.space)
            if box.mask is not None and box.char not in SPACES:
                by_char.setdefault(box.char, {}).setdefault(box.mask, set()).add(box.rect)
    for screen in screens:
        for box in screen.boxes:
            if box.mask is None:
                box.verdict = "off the frame"
            elif box.char in SPACES:
                box.verdict = "blank" if not any(any(row) for row in box.mask) else "not blank"
            else:
                if not any(any(row) for row in box.mask):
                    box.verdict = "empty"
                    continue
                places = sorted((len(at) for at in by_char[box.char].values()), reverse=True)
                common = max(by_char[box.char], key=lambda mask: len(by_char[box.char][mask]))
                if not centred(common):
                    box.verdict = "off its character"
                elif places[0] < 2 or places[1:2] == places[:1]:
                    box.verdict = "unsure"
                else:
                    box.verdict = "lines up" if box.mask == common else "differs"


def table(screens: list[Screen]) -> str:
    """The counts and the verdict for each screen, as a Markdown table: no game text."""
    rows = ["| Screen | Layout | Boxes | Of them earlier | Line up | Unsure | Misses | Verdict |",
            "|---|---|---|---|---|---|---|---|"]
    frames = Counter(s.size for s in screens if s.size)
    spaces = Counter(s.space for s in screens if s.space)
    head = ("Frames " + ", ".join(f"{w} × {h} ({n})" for (w, h), n in sorted(frames.items())) +
            "; space " + (", ".join(f"{w:g} × {h:g} ({n})" for (w, h), n in sorted(spaces.items())) or "none") +
            ". A box is drawn at its place in space scaled to the frame's size, the frame's top left at space's 0, 0.")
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
        rectangle(box.rect, (255, 0, 255) if box.verdict in ("differs", "off the frame") else colours[n % 2])
    return image


def check(script: Path, snaps: list[Path], out: Path | None = None, **options) -> list[Screen]:
    """Runs, judges, and with `out` writes the pictures, table.md and screens.json there."""
    screens = run_sequence(script, snaps, **options)
    judge(screens)
    if out is not None:
        out.mkdir(parents=True, exist_ok=True)
        for screen in screens:
            if screen.frame is not None and screen.state == "layout":
                buffer = io.BytesIO()
                draw(screen).save(buffer, "PNG")
                (out / f"{screen.name}.png").write_bytes(buffer.getvalue())
        (out / "table.md").write_text(table(screens), encoding="utf-8")
        (out / "screens.json").write_text(json.dumps(
            [{"screen": s.name, "state": s.state, **s.counts(), "verdict": s.verdict(),
              "misses": [{"rect": b.rect, "earlier": b.earlier, "verdict": b.verdict, "cut": b.cut}
                         for b in s.boxes if b.verdict in ("differs", "not blank", "off the frame", "empty",
                                                           "off its character") or
                         (b.cut and b.verdict == "lines up")]} for s in screens], indent=1), encoding="utf-8")
    return screens
