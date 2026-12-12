"""Where what a script said differs from the rows read off a screen's picture, character by character.

`check.agreement` is a share, and a screen passes a bar at 80%: one wrong kanji in a line passes unseen. This says
which characters differ, and tells apart a mark (punctuation, a symbol), a wrong character, and text that is on the
screen and wasn't said."""

from __future__ import annotations

import unicodedata
from difflib import SequenceMatcher

SAME, PUNCTUATION, WRONG, LESS, MORE = "same", "punctuation", "wrong", "less", "more"


def tight(text: str) -> str:
    """Width and spaces aside: a picture shows neither surely."""
    return "".join(c for c in unicodedata.normalize("NFKC", text) if not c.isspace())


def letters(text: str) -> str:
    """The letters, digits and kana alone; U+FFFD, a character the script couldn't read, is kept as one."""
    return "".join(c for c in tight(text) if unicodedata.category(c)[0] in "LNM" or c == "�")


def _parts(row: str, said: str) -> tuple[list, list, list]:
    """What it takes to make `said` of `row`: characters changed ([row's, said's]), left out, and put in."""
    changed, missing, extra = [], [], []
    for op, a, b, c, d in SequenceMatcher(None, row, said, autojunk=False).get_opcodes():
        if op == "equal":
            continue
        both = min(b - a, d - c)
        changed += [[x, y] for x, y in zip(row[a:a + both], said[c:c + both])]
        if b - a > both:
            missing.append(row[a + both:b])
        if d - c > both:
            extra.append(said[c + both:d])
    return changed, missing, extra


def difference(said: list[tuple[str, str]], seen: list[str]) -> dict:
    """`said`: each text with its speaker's name ("" for none), in order; `seen`: the rows read off the picture.
    Gives `kinds` (same, or punctuation, or any of wrong, less, more) and what differs: `changed` pairs, `missing`
    (on the picture, not said), `extra` (said, not among the rows), and `punctuation` pairs where only marks differ.
    A name the script gives apart from its line isn't held against rows that leave it out."""
    whole = "".join(seen)
    ways = ["".join(name + text for name, text in said), "".join(text for _, text in said)]
    best = None
    for way in ways:
        changed, missing, extra = _parts(letters(whole), letters(way))
        cost = len(changed) + sum(map(len, missing)) + sum(map(len, extra))
        if best is None or cost < best[0]:
            best = (cost, way, changed, missing, extra)
    _, way, changed, missing, extra = best
    kinds = [kind for kind, found in ((WRONG, changed), (LESS, missing), (MORE, extra)) if found]
    out = {}
    if kinds:
        out = {key: found for key, found in (("changed", changed), ("missing", missing), ("extra", extra)) if found}
    elif tight(whole) != tight(way):
        kinds, (swapped, gone, added) = [PUNCTUATION], _parts(tight(whole), tight(way))
        out = {"punctuation": swapped + [[g, ""] for g in gone] + [["", a] for a in added]}
    return {"kinds": kinds or [SAME], **out}
