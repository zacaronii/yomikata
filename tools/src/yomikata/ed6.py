"""Falcom's ED6 scena (the Sora no Kiseki games' map and event programs), as they stand loaded in memory
(`yomikata ed6`): the header's tables, the triggers that start a function when the party walks into a box, the
people, and the functions' offsets.

A scena starts with its map's name (10 bytes) and its file's (14), the map's number and its music (16 bits each), a
word of flags and eight words of included scena (0xFFFFFFFF for none). From 0x42 stand (offset, count) pairs, 16
bits each, from the scena's start: two chip lists (4 bytes an entry), the people (32 bytes), the monsters (32), the
triggers (32) and the actors (36); at 0x5A the string table's offset, at 0x5C the first function's, and at 0x60 the
function table's offset and size (16-bit offsets, one a function). A trigger is the box's two corners, x, y and z each (32-bit, the game's units),
a word of flags (64: switched off) and the function it runs. A person's entry starts with where they stand (x, y
and z) and their facing.

Read off Sora no Kiseki the 3rd's scena in memory (PSP, ULJM05353): the airship's event map E1110, whose
triggers lead out of its party hall. Nothing of a game is kept here.
"""

from __future__ import annotations

import re
import struct
from dataclasses import dataclass

TABLES = ("chips", "chip_frames", "people", "monsters", "triggers", "actors")
SIZES = {"chips": 4, "chip_frames": 4, "people": 32, "monsters": 32, "triggers": 32, "actors": 36}
SWITCHED_OFF = 64


class Ed6Error(Exception):
    pass


@dataclass
class Trigger:
    corner: tuple[int, int, int]
    other: tuple[int, int, int]
    flags: int
    function: int

    @property
    def middle(self) -> tuple[int, int, int]:
        return tuple((a + b) // 2 for a, b in zip(self.corner, self.other))

    @property
    def off(self) -> bool:
        return bool(self.flags & SWITCHED_OFF)


@dataclass
class Scena:
    map_name: str
    file: str
    tables: dict[str, tuple[int, int]]
    triggers: list[Trigger]
    people: list[tuple[int, int, int]]
    functions: list[int]
    data: bytes

    def function(self, number: int) -> bytes:
        """A function's bytes (to the next function's start, or the function table)."""
        if not 0 <= number < len(self.functions):
            raise Ed6Error(f"no function {number}: the scena has {len(self.functions)}")
        start = self.functions[number]
        ends = [f for f in self.functions if f > start] + [self.function_table]
        return self.data[start:min(ends)]

    @property
    def function_table(self) -> int:
        return self._table

    def strings(self, number: int) -> list[str]:
        """The Shift-JIS runs in a function, in order (its names and lines; for looking only, never kept)."""
        runs = re.findall(rb"(?:[\x81-\x9f\xe0-\xef][\x40-\xfc]|[\x20-\x7e]){3,}", self.function(number))
        return [r.decode("cp932", "replace") for r in runs]


def parse(data: bytes) -> Scena:
    """A scena from its bytes as loaded (the scena's start first)."""
    if len(data) < 0x64:
        raise Ed6Error("too short for a scena's header")
    name = data[0:10].split(b"\0")[0].decode("ascii", "replace")
    file = data[10:24].split(b"\0")[0].decode("ascii", "replace")
    if not file or not re.fullmatch(r"[\w.]+", file):
        raise Ed6Error("no scena's file name at +10: not a scena's start")
    pairs = struct.unpack_from("<12H", data, 0x42)
    tables = {t: (pairs[2 * i], pairs[2 * i + 1]) for i, t in enumerate(TABLES)}
    table, size = struct.unpack_from("<2H", data, 0x60)
    for t, (at, count) in tables.items():
        if at + count * SIZES[t] > len(data):
            raise Ed6Error(f"the {t} table runs past the scena's end")
    if table + size > len(data) or size % 2:
        raise Ed6Error("the function table runs past the scena's end")
    at, count = tables["triggers"]
    triggers = []
    for k in range(count):
        v = struct.unpack_from("<8i", data, at + 32 * k)
        triggers.append(Trigger(v[0:3], v[3:6], v[6], v[7]))
    at, count = tables["people"]
    people = [struct.unpack_from("<3i", data, at + 32 * k) for k in range(count)]
    functions = list(struct.unpack_from(f"<{size // 2}H", data, table))
    scena = Scena(name, file, tables, triggers, people, functions, data)
    scena._table = table
    return scena
