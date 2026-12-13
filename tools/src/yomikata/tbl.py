"""Thingy tables (.tbl), the ROM-hacking format: `0100=学`, `/FFFF` end, `*FFFE` newline.

Keys are hex in memory byte order. Values are short: a table maps codes to characters, never to script text, so
long values are refused (the catalog holds no game text)."""

from __future__ import annotations

import re
from dataclasses import dataclass, field
from pathlib import Path

MAX_VALUE = 8
LINE = re.compile(r"^([0-9A-Fa-f]{2,8})=(.*)$")


class TableError(ValueError):
    pass


@dataclass
class Table:
    chars: dict[bytes, str] = field(default_factory=dict)
    end: set[bytes] = field(default_factory=set)
    newline: set[bytes] = field(default_factory=set)

    def update(self, other: "Table") -> None:
        self.chars.update(other.chars)
        self.end |= other.end
        self.newline |= other.newline


def parse(text: str, name: str = "table") -> Table:
    t = Table()
    for n, raw in enumerate(text.splitlines(), 1):
        line = raw.rstrip("\r")
        if not line.strip() or line.startswith(("#", ";")):
            continue
        if line[0] in "/*":
            key = line[1:].split()[0] if line[1:].split() else ""
            if not re.fullmatch(r"([0-9A-Fa-f]{2})+", key):
                raise TableError(f"{name}:{n}: bad control line {line!r}")
            (t.end if line[0] == "/" else t.newline).add(bytes.fromhex(key))
            continue
        m = LINE.match(line)
        if not m or len(m.group(1)) % 2:
            raise TableError(f"{name}:{n}: expected HEX=character, got {line!r}")
        if len(m.group(2)) > MAX_VALUE:
            raise TableError(f"{name}:{n}: value longer than {MAX_VALUE} characters (tables map codes, not text)")
        t.chars[bytes.fromhex(m.group(1))] = m.group(2)
    return t


def load(paths: list[Path]) -> Table:
    """Tables applied in order; later ones win."""
    out = Table()
    for p in paths:
        out.update(parse(Path(p).read_text(encoding="utf-8"), str(p)))
    return out


def decode(data: bytes, table: Table, unit: int, controls: dict[str, str] | None = None,
           codes: dict[bytes, int] | None = None) -> str:
    """`data` as text, `unit` bytes per code. An end code is a blank line and a newline code a line break, whether
    the table marks them or an entry's `controls` do; `page` and `clear` are a blank line too, any other control
    is nothing, and a code the table lacks is U+FFFD. `codes` (the bytes a code starts with -> its length with
    its arguments) are looked for first and are nothing."""
    means = {bytes.fromhex(code): what for code, what in (controls or {}).items()}
    out, i = [], 0
    while i + unit <= len(data):
        leads = [lead for lead in codes or () if data.startswith(lead, i)]
        if leads:
            i += codes[max(leads, key=len)]
            continue
        code = data[i:i + unit]
        what = "end" if code in table.end else "newline" if code in table.newline else means.get(code)
        if what in ("end", "page", "clear"):
            out.append("\n\n")
        elif what == "newline":
            out.append("\n")
        elif what is None:
            out.append(table.chars.get(code, "�"))
        i += unit
    return "".join(out)


def cut(data: bytes, table: Table, unit: int) -> list[bytes]:
    """`data` as codes, for tables that mix widths too (docs/format.md, "Codes of two widths"): the longest code the
    tables list at each place; where they list none, as many bytes as the listed codes beginning with the byte
    there have, and `unit` when none does. No code begins a longer one (the validator's rule), so the first byte
    decides."""
    codes = {*table.chars, *table.end, *table.newline}
    widths = sorted({len(c) for c in codes}, reverse=True)
    leads = {c[0]: len(c) for c in sorted(codes, key=len) if len(c) > unit}
    out, i = [], 0
    while i < len(data):
        n = next((w for w in widths if i + w <= len(data) and data[i:i + w] in codes), None) or leads.get(data[i], unit)
        if i + n > len(data):
            break
        out.append(data[i:i + n])
        i += n
    return out
