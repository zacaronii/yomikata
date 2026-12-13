"""The nightly regression check (`yomikata regress`, docs/regress.md): every merged entry's bar screens read again
with the catalog's current script, against what they read before.

A bar screen is a harness snap whose .json has rows read off its picture (`ocr`, from snap_lines). They are kept
apart from the harness's snaps, in scratch's regress/keep/<id>/, whole, so that a snap written later under the
same name (or a scratch folder cleared) can't take a bar away: the harness never writes there. Each night the
kept snaps are read again offline, as `compare` with `reread` reads them (the script ticked over the still snap,
its regions beside it, the cartridge from the game's file where the platform has one), and each one's agreement
with the rows read off its picture, and its text's hash, are held against a baseline (regress/baseline.json):
the first reading of each. Only names, numbers and hashes are written: never the game's text; but the rows each
baseline was taken against are kept beside it (regress/held.json, as private as the kept snaps they come from).

Where a screen's rows come from is in its .json (`ocr_source`). Only rows read blind, by a reader who saw the picture
and not the script's text, say whether the script is right. Rows typed by whoever wrote the script, copied from what
it said, or of unknown source (every bar from before this was kept) say only that it reads as it did: the report
counts those screens as unchanged, never as correct.

A fall is a screen read worse than at its best so far: its agreement down by more than DROP, or from AGREE or more
to less; text added that its rows don't have (a line said twice, stray characters), which agreement can't show; a
script that no longer loads over it; or a screen the baseline holds and the night didn't read at all. The report says
which and the exit status is 1. A fall stays out of the baseline until it is accepted: by a reviewed line of the entry
for that screen (`regress`'s accepted: its numbers before and now, and why), or by hand (`--accept <id>`). The same text
held to rows that were read anew is no fall, whatever it agrees: the script reads as it did; and another text is held
to the rows as they were, so that new rows and a worse reading on one night can't hide each other. A reading that
changed otherwise is noted and becomes the baseline, and the best agreement so far is kept beside it, so that small
drops can't add up unseen. A night with no screen to read raises NothingRead: it checked nothing, and isn't clean."""

from __future__ import annotations

import datetime as dt
import json
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from . import snapfile
from .check import SPACE, agreement
from .romfont import text_hash

AGREE = 0.8
DROP = 0.05                  # how far a screen's agreement may be under its best before it is a fall
ADDED = 0.2                  # how much text beyond its rows a reading may gain, as a share of the rows' characters,
ADDED_LEAST = 3              # and at least this many characters
FRAMES = 300                 # ticks over each snap: some scripts wait past 150 for the page to stand (docs/regress.md)
KEEP, BASELINE, IDS, HELD = "keep", "baseline.json", "ids.json", "held.json"
# Why a screen's blind rows hold text the script doesn't say (`ocr_beside`'s cause), as far as it is known.
CAUSES = ("older lines still in the window", "marks only", "not known")


class NothingRead(RuntimeError):
    """No kept bar screen was read: a wrong folder, a pool not mounted. Not a clean night."""


@dataclass
class Row:
    """One kept bar screen, read again."""
    id: str
    snap: str
    agreement: float | None      # None: the script didn't load over it
    hash: str
    length: int
    error: str | None = None
    how: str = "still"           # still, sequence (read across its page's typing), or after another (below)
    source: str = "unknown"      # where its rows come from: blind, typed, copied, or unknown
    beside: float | None = None  # its agreement with blind rows kept beside those (`ocr_beside`), where it has some
    cause: str = ""              # and why they differ, as their writer told it
    after: str = ""              # the kept snap ticked first, where it was read after another
    nothing: str = ""            # why there is nothing to read on it, where its entry says so
    rows: int = 0                # how many characters its rows have, spaces aside
    held: str = ""               # the hash of its rows: what it agrees with changes when they are read anew
    accepted: tuple = ()         # its entry's line for it: best agreement before, agreement now, characters beyond its
                                 # rows now, and why
    ocr: list[str] = field(default_factory=list, repr=False)           # the rows themselves
    was: tuple = ()              # where its rows aren't those its baseline was taken against: its agreement with
                                 # those, and how many characters they have


@dataclass
class Report:
    rows: list[Row] = field(default_factory=list)
    fell: list[tuple[Row, dict]] = field(default_factory=list)
    why: dict[tuple[str, str], str] = field(default_factory=dict)      # (id, snap) of each that fell -> how
    lost: list[str] = field(default_factory=list)             # <id>/<snap> in the baseline, and not read tonight
    accepted: list[tuple[Row, dict]] = field(default_factory=list)     # worse, as its entry's reviewed line says it is
    dropped: list[str] = field(default_factory=list)          # gone before this check kept watch over screens going
    reheld: list[Row] = field(default_factory=list)           # of `changed`: the same text, held to other rows
    changed: list[tuple[Row, dict]] = field(default_factory=list)
    new: list[Row] = field(default_factory=list)
    kept: int = 0
    skipped: dict[str, str] = field(default_factory=dict)     # game path -> why it isn't checked

    @property
    def silent(self) -> dict[str, list[Row]]:
        """The bar screens over which the script said nothing, by game: never a pass, whatever the baseline says.
        Not those whose entry says there is nothing to read on them."""
        out: dict[str, list[Row]] = {}
        for row in self.rows:
            if row.length == 0 and not (row.nothing and row.error is None):
                out.setdefault(row.id, []).append(row)
        return out

    @property
    def failed(self) -> bool:
        return bool(self.fell or self.lost)


def bar_snaps(snaps: Path) -> dict[str, list[str]]:
    """The harness's snaps with rows read off their picture, by the game's path: what a bar was measured on."""
    out: dict[str, list[str]] = {}
    for meta_path in sorted(snaps.glob("*.json")):
        try:
            meta = json.loads(meta_path.read_text(encoding="utf-8"))
        except (OSError, ValueError):
            continue
        stem = meta_path.name[:-len(".json")]
        if meta.get("ocr") and meta.get("game") and (snaps / f"{stem}.ram.gz").is_file():
            out.setdefault(meta["game"], []).append(stem)
    return out


def sequence_of(folder: Path, stem: str) -> list[str]:
    """A bar snap's sequence: the snaps taken across its page's typing, <stem>-seq-00, -01, …, in order (none for
    a bar read as a still snap). In order by number: by name, frame 100 would come before frame 11."""
    at = len(stem) + len("-seq-")
    names = [p.name[:-len(".ram.gz")] for p in folder.glob(f"{stem}-seq-*.ram.gz")]
    return sorted((n for n in names if n[at:].isdigit()), key=lambda n: int(n[at:]))


def how(entry: Path) -> dict:
    """What an entry asks of this check (its `regress`), as the object it may be short for; empty where it asks nothing."""
    try:
        asks = json.loads(entry.read_text(encoding="utf-8")).get("regress")
    except (OSError, ValueError):
        return {}
    return {"sequence": True} if asks == "sequence" else asks if isinstance(asks, dict) else {}


def asked(entry: Path) -> tuple[bool, list[str]]:
    """How an entry asks for its bar screens to be read: by sequence; or after another, with the two bar snaps it
    names, for a script that takes the page already up when it starts as said."""
    asks = how(entry)
    return asks.get("sequence") is True, list(asks.get("after_another") or [])


def nothing_on(entry: Path) -> dict[str, str]:
    """The bar snaps an entry says there is nothing to read on (nothing_to_read), each with why."""
    return dict(how(entry).get("nothing_to_read") or {})


def accepted_on(entry: Path) -> dict[str, tuple]:
    """The bar snaps an entry has a reviewed line for (accepted): the numbers it gives each, and why."""
    return {snap: (*numbers, one["why"]) for one in how(entry).get("accepted") or [] for snap, numbers in one["screens"].items()}


def _script(catalog: Path, release) -> Path | None:
    path = catalog / "games" / release.platform / f"{release.id}.lua"
    return path if path.is_file() else None


def keep(scratch: Path, games: Path, catalog: Path, identify=None) -> tuple[int, dict[str, str]]:
    """Copies the bar snaps of every game the catalog has a script for into regress/keep/<id>/, whole (a snap kept
    as a difference from another is written out in full), with its .json and regions. One already kept is left
    as it is. Gives how many were copied, and the games not checked, with why."""
    from .identify import identify as identify_game
    from .inbox import write_json
    identify = identify or identify_game
    folder, ids_path = scratch / "regress", scratch / "regress" / IDS
    ids = json.loads(ids_path.read_text(encoding="utf-8")) if ids_path.is_file() else {}
    copied, skipped = 0, {}
    snaps = scratch / "snaps"
    for game, stems in bar_snaps(snaps).items():
        if game not in ids:
            try:
                release = identify(games / game)
                ids[game] = [release.platform, release.id]
            except Exception as e:                # a game not in the library any more, or not identified
                skipped[game] = f"not identified: {e}"
                continue
        platform, gid = ids[game]
        if not (catalog / "games" / platform / f"{gid}.lua").is_file():
            skipped[game] = "no merged script"
            continue
        into = folder / KEEP / gid
        into.mkdir(parents=True, exist_ok=True)
        lost = []
        for stem in stems:
            if (into / f"{stem}.json").is_file():
                continue
            group = sequence_of(snaps, stem)
            try:
                parts = [(part, snapfile.read(part)) for one in (*group, stem)
                         for part in sorted(snaps.glob(f"{one}.*.gz"))
                         if "." not in part.name[len(one) + 1:-len(".gz")]]       # not a savestate kept beside it
            except snapfile.SnapError:
                lost.append(stem)                 # kept as a difference from a snap that is gone: can't be read
                continue
            for part, data in parts:
                snapfile.write(into / part.name, data, None)
            for one in (*group, stem):
                for side in (f"{one}.json", f"{one}.png"):
                    if (snaps / side).is_file():
                        shutil.copyfile(snaps / side, into / side)
            copied += 1
        if lost:
            skipped[f"{game} ({len(lost)} snaps)"] = (f"{len(lost)} bar snaps can't be read (each kept as a "
                                                       f"difference from a snap that is gone): {', '.join(lost[:5])}"
                                                       + (" …" if len(lost) > 5 else ""))
    folder.mkdir(parents=True, exist_ok=True)
    write_json(ids_path, ids)
    return copied, skipped


def _rom(games: Path, game: str, platform: str) -> bytes | None:
    """The game's file as a cartridge, for the platforms whose script may read one; None for the others."""
    from .harness.machine import CARTRIDGE, NATIVE_CARTRIDGE
    if platform not in (*CARTRIDGE, *NATIVE_CARTRIDGE, "sfc"):
        return None
    path = games / game
    if path.suffix.lower() == ".zip":
        import zipfile
        with zipfile.ZipFile(path) as z:
            members = [m for m in z.infolist() if not m.is_dir()]
            return z.read(max(members, key=lambda m: m.file_size)) if members else None
    return path.read_bytes() if path.is_file() else None


def reread(scratch: Path, games: Path, catalog: Path, frames: int = FRAMES) -> list[Row]:
    """Every kept bar screen read again with the catalog's current script."""
    from .run import Reading, run
    folder = scratch / "regress"
    ids_path = folder / IDS
    ids = json.loads(ids_path.read_text(encoding="utf-8")) if ids_path.is_file() else {}
    by_id = {gid: (game, platform) for game, (platform, gid) in ids.items()}
    held_path = folder / HELD
    held = json.loads(held_path.read_text(encoding="utf-8")) if held_path.is_file() else {}
    rows = []
    for into in sorted(p for p in (folder / KEEP).glob("*") if p.is_dir()):
        gid = into.name
        if gid not in by_id:
            continue
        game, platform = by_id[gid]
        script = catalog / "games" / platform / f"{gid}.lua"
        stems = sorted(p.name[:-len(".json")] for p in into.glob("*.json") if "-seq-" not in p.name)
        sequence_entry, others = asked(script.with_suffix(".json"))
        nothing, accepts = nothing_on(script.with_suffix(".json")), accepted_on(script.with_suffix(".json"))
        if not script.is_file() or not stems:
            continue
        try:
            rom = _rom(games, game, platform)
        except OSError:
            rom = None
        groups = {s: sequence_of(into, s) for s in stems}
        # The snap each still one is read after: the first the entry names, and that one after the second. None
        # where either isn't kept: every screen is then read still, and the report says so.
        first = {s: others[s == others[0]] for s in stems if not groups[s]} \
            if len(others) == 2 and all(o in stems for o in others) else {}
        still = [s for s in stems if not groups[s] and s not in first]
        try:
            readings = dict(zip(still, run(script, [into / f"{s}.ram.gz" for s in still], frames=frames, rom=rom)))
            for s in stems:
                if groups[s]:
                    # Read as in play: the snaps across the page's typing one tick each, then the bar snap held.
                    seq = run(script, [into / f"{x}.ram.gz" for x in (*groups[s], s)], sequence=True, hold=frames,
                              rom=rom)
                    whole = Reading(s, events=[e for r in seq for e in r.events],
                                    error=next((r.error for r in seq if r.error), None))
                    readings[s] = whole
                elif s in first:
                    # The other snap one tick, then this one held: only what is said over this one is its reading.
                    two = run(script, [into / f"{x}.ram.gz" for x in (first[s], s)], sequence=True, hold=frames, rom=rom)
                    readings[s] = Reading(s, events=two[-1].events if len(two) == 2 else [],
                                          error=next((r.error for r in two if r.error), None))
        except Exception as e:                    # the script can't be made ready (a module missing): each falls
            readings = {s: Reading(s, error=f"the script can't run: {e}") for s in stems}
        readings = [readings[s] for s in stems]
        for stem, reading in zip(stems, readings):
            meta = json.loads((into / f"{stem}.json").read_text(encoding="utf-8"))
            story = reading.story()
            if groups[stem]:
                # A sequence: the page said by the bar snap's first tick (the last saying up to it), or, for a
                # script that says it once it has stood, the first after; not what the held snap says later, nor
                # an earlier page the sequence's first frames still showed.
                at = len(groups[stem]) + 1
                upto = [e for e in story if e.get("frame", 0) <= at]
                story = upto[-1:] or story[:1]
            said = "\n".join(part for e in story for part in (e.get("speaker") or "", e["text"]) if part)
            how = "sequence" if groups[stem] else "after another" if stem in first else \
                "still, sequence wanted" if sequence_entry else "still, another wanted" if others else "still"
            beside = meta.get("ocr_beside") or {}
            ocr = meta.get("ocr") or []
            old = held.get(f"{gid}/{stem}", ocr)
            was = (round(agreement(said, old), 2), _characters(old)) if old != ocr and not reading.error else ()
            rows.append(Row(gid, stem, None if reading.error else round(agreement(said, ocr), 2),
                            text_hash(said.encode("utf-8")), len(said), reading.error, how,
                            meta.get("ocr_source") or "unknown",
                            round(agreement(said, beside.get("rows") or []), 2) if beside else None,
                            (beside.get("cause") if beside.get("cause") in CAUSES else CAUSES[-1]) if beside else "",
                            first.get(stem, ""), nothing.get(stem, ""),
                            _characters(ocr), text_hash("\n".join(ocr).encode("utf-8")), accepts.get(stem, ()),
                            ocr, was))
    return rows


def _characters(rows: list[str]) -> int:
    return len(SPACE.sub("", "".join(rows)))


def added(reading: dict, rows: int) -> float:
    """How many characters a reading has beyond the part of the rows it found: what `agreement` doesn't count."""
    return round((reading.get("length") or 0) - (reading.get("agreement") or 0) * rows, 1)


def _judged(row: Row, before: dict) -> tuple[float | None, int]:
    """The agreement a screen is judged by, and its rows' characters: with the rows its baseline was taken against,
    where they are others now."""
    return row.was if row.was and row.held != before.get("held") else (row.agreement, row.rows)


def _beyond(row: Row, before: dict) -> float:
    agrees, rows = _judged(row, before)
    return added({"length": row.length, "agreement": agrees}, rows)


def speaks(row: Row, before: dict) -> bool:
    """Whether a screen that read nothing now reads what its rows have: what else it says has no earlier reading to
    be held to, and is the measure from now on."""
    return before.get("length") == 0 and row.length > 0 and (_judged(row, before)[0] or 0) >= AGREE


def fall(row: Row, before: dict) -> str:
    """How a screen reads worse than at its best so far, in a few words; empty when it doesn't."""
    best = before.get("best", before.get("agreement"))
    agrees, rows = _judged(row, before)
    if agrees is None:
        return "the script doesn't load" if best is not None else ""
    if best is not None and (round(best - agrees, 2) > DROP or agrees < AGREE <= best):
        return "agrees less"
    least = before.get("added", added(before, rows))
    if rows and not speaks(row, before) and _beyond(row, before) - least > max(ADDED_LEAST, ADDED * rows):
        return "says more than its rows have"
    return ""


def reheld(row: Row, before: dict) -> bool:
    """Whether a screen says what it said, and only the rows it is held to are others. A baseline from before the rows'
    hash was kept doesn't say: there, the same text agreeing otherwise means so."""
    if row.agreement is None or before.get("agreement") is None or row.hash != before.get("hash"):
        return False
    return row.held != before["held"] if "held" in before else row.agreement != before["agreement"]


def is_accepted(row: Row, before: dict) -> bool:
    """Whether a fall is the one its entry's line tells of: from that best, to that agreement or better, and with no
    more text beyond its rows."""
    if not row.accepted or row.agreement is None:
        return False
    old, new, beyond, _ = row.accepted
    agrees, _ = _judged(row, before)
    best = before.get("best", before.get("agreement"))
    return best is not None and round(abs(best - old), 2) <= 0.01 and round(new - agrees, 2) <= 0.01 \
        and _beyond(row, before) <= beyond + 1


def judge(rows: list[Row], baseline: dict, accept: tuple[str, ...] = ()) -> tuple[Report, dict]:
    """The rows against the baseline: what fell, what changed, what is new; and the baseline to keep."""
    report, out = Report(rows=rows), dict(baseline)
    for row in rows:
        key = f"{row.id}/{row.snap}"
        now = {"agreement": row.agreement, "hash": row.hash, "length": row.length,
               "best": row.agreement, "added": added(vars(row), row.rows), "held": row.held}
        before = baseline.get(key)
        if before is None:
            report.new.append(row)
            out[key] = now
            continue
        if reheld(row, before):
            report.reheld.append(row)               # its best was against other rows: it starts anew
        elif row.id not in accept:
            why = fall(row, before)
            if why and is_accepted(row, before):
                report.accepted.append((row, before))
                out[key] = now
                continue
            if why:
                report.fell.append((row, before))
                report.why[row.id, row.snap] = why
                continue
            was = before.get("best", before.get("agreement"))
            if was is not None and row.agreement is not None and not row.was:      # against other rows it starts anew
                now["best"] = max(was, row.agreement)
                if not speaks(row, before):
                    now["added"] = min(before.get("added", added(before, row.rows)), now["added"])
        if row.hash != before.get("hash") or row.agreement != before.get("agreement"):
            report.changed.append((row, before))
        out[key] = now
    read = {f"{row.id}/{row.snap}" for row in rows}
    for key in sorted(set(baseline) - read):
        if key.split("/", 1)[0] in accept:
            del out[key]
        elif "best" not in baseline[key]:           # not read for some time: the last night's baseline had `best`
            del out[key]
            report.dropped.append(key)
        else:
            report.lost.append(key)
    return report, out


def markdown(report: Report, day: str) -> str:
    """The night's report: names, counts and agreements; never the text."""
    games: dict[str, list[Row]] = {}
    for row in report.rows:
        games.setdefault(row.id, []).append(row)
    fell = {(r.id, r.snap) for r, _ in report.fell}
    changed = {(r.id, r.snap) for r, _ in report.changed}
    silent = report.silent
    blank = [r for r in report.rows if r.nothing and r.length == 0 and r.error is None]
    blanks = f" {len(blank)} more have nothing to read, as their entries say." if blank else ""
    lines = [f"# Regression check, {day}", "",
             f"{len(report.rows)} bar screens of {len(games)} games read again; {len(report.fell)} fell, "
             f"{len(report.lost)} not read any more, {len(report.accepted)} worse as accepted, {len(report.changed)} changed, "
             f"{len(report.new)} new; {report.kept} snaps newly kept. "
             f"{sum(len(r) for r in silent.values())} screens of {len(silent)} games read nothing, and aren't checked.{blanks}", "",
             "Agreeing with blind rows: the script's text agrees (80% or more) with rows read off the picture by "
             "someone who hadn't seen it. Unchanged only: it agrees with rows typed, copied or of unknown source, "
             "which says that it reads as it did, not that it is correct.", "",
             "| Game | Screens | Agreeing with blind rows | Unchanged only | Read nothing | Changed | Fell |",
             "|---|---|---|---|---|---|---|"]
    for gid, rows in sorted(games.items()):
        agreeing = [r for r in rows if r.agreement is not None and r.agreement >= AGREE]
        blind_rows = sum(1 for r in agreeing if r.source == "blind")
        unchanged = sum(1 for r in agreeing if r.source != "blind" and (r.id, r.snap) not in changed)
        lines.append(f"| {gid} | {len(rows)} | {blind_rows} | {unchanged} | {len(silent.get(gid, ()))} "
                     f"| {sum((r.id, r.snap) in changed for r in rows)} "
                     f"| {sum((r.id, r.snap) in fell for r in rows)} |")
    again = {(r.id, r.snap) for r in report.reheld}
    for title, items in (("Fell", report.fell), ("Worse, as accepted", report.accepted), ("Changed", report.changed)):
        if items:
            lines += ["", f"## {title}", ""]
            for row, before in items:
                agrees = _judged(row, before)[0] if title != "Changed" else row.agreement
                now = "didn't load" if agrees is None else f"{agrees:.2f}"
                was = before.get("agreement") if title == "Changed" else before.get("best", before.get("agreement"))
                more = f"; {beyond:g} characters beyond its rows" if (beyond := _beyond(row, before)) >= 1 else ""
                why = f" ({report.why[row.id, row.snap]}{more})" if title == "Fell" else \
                    f" ({row.accepted[-1]})" if title == "Worse, as accepted" else \
                    ", the same text held to other rows" if (row.id, row.snap) in again else ""
                lines.append(f"- {row.id} {row.snap}: {was} -> {now}{why}"
                             f"{', text changed' if row.hash != before.get('hash') else ''}")
    if report.lost:
        lines += ["", "## Not read any more", "",
                  "In the baseline, and not read tonight: the script is gone or renamed, or the kept snap is.", ""]
        gone: dict[str, list[str]] = {}
        for key in report.lost:
            gone.setdefault(key.split("/", 1)[0], []).append(key.split("/", 1)[1])
        lines += [f"- {gid}: {len(names)} screens: {', '.join(names[:5])}{' …' if len(names) > 5 else ''}"
                  for gid, names in gone.items()]
    if report.dropped:
        lines += ["", f"{len(report.dropped)} screens of the baseline were gone before screens going were watched, and "
                  f"are dropped from it: {', '.join(sorted({k.split('/', 1)[0] for k in report.dropped}))}."]
    if silent:
        lines += ["", "## Read nothing", "",
                  "Their scripts say nothing over these bar screens, so they aren't checked: not a pass (a fall can't "
                  "show; a change still does).", ""]
        for gid, rows in sorted(silent.items()):
            why = next((r.error for r in rows if r.error), None) or "loads, and says nothing"
            some = "" if len(rows) == len(games[gid]) else \
                f" ({', '.join(r.snap for r in rows[:5])}{' …' if len(rows) > 5 else ''})"
            lines.append(f"- {gid}: {len(rows)} of {len(games[gid])} screens: {why}{some}")
    spoken = [r for r in report.rows if r.nothing and r.length]
    if spoken:
        lines += ["", "## Read, though the entry says there is nothing to", ""]
        lines += [f"- {r.id} {r.snap}: {r.nothing}" for r in spoken]
    beside = {gid: [r for r in rows if r.beside is not None] for gid, rows in sorted(games.items())}
    if any(beside.values()):
        lines += ["", "## Blind rows show text the script doesn't say", "",
                  "Screens whose blind rows are kept beside the rows they are held to, as the two differ: the picture "
                  "shows more than the script says there. None is counted as agreeing with blind rows.", ""]
        for gid, rows in beside.items():
            apart = [r for r in rows if r.beside < AGREE]
            causes = ", ".join(f"{cause} {n}" for cause in CAUSES if (n := sum(r.cause == cause for r in apart)))
            if apart:
                lines.append(f"- {gid}: {len(apart)} of {len(games[gid])} screens ({causes})")
            if len(rows) > len(apart):
                lines.append(f"- {gid}: {len(rows) - len(apart)} screens now agree with their blind rows, which can "
                             f"become the rows they are held to")
    sequences = {gid: sum(r.how == "sequence" for r in rows) for gid, rows in sorted(games.items())}
    wanted = {gid: sum(r.how == "still, sequence wanted" for r in rows) for gid, rows in sorted(games.items())}
    if any(sequences.values()) or any(wanted.values()):
        lines += ["", "## Read as sequences", ""]
        lines += [f"- {gid}: {n} of {len(games[gid])} screens read across their typing" for gid, n in sequences.items() if n]
        lines += [f"- {gid}: {n} screens kept still, though the entry reads by sequence: take them again with "
                  f"their sequences" for gid, n in wanted.items() if n]
    after = {gid: [r for r in rows if r.how == "after another"] for gid, rows in sorted(games.items())}
    lacking = {gid: sum(r.how == "still, another wanted" for r in rows) for gid, rows in sorted(games.items())}
    if any(after.values()) or any(lacking.values()):
        lines += ["", "## Read after another snap", "",
                  "Their scripts take the page already up when they start as said: another kept snap was ticked first, "
                  "so that the screen's page comes as a new one.", ""]
        for gid, rows in after.items():
            for other in dict.fromkeys(r.after for r in rows):
                snaps = [r.snap for r in rows if r.after == other]
                lines.append(f"- {gid}, after {other}: {len(snaps)} of {len(games[gid])} screens: {', '.join(snaps)}")
        lines += [f"- {gid}: {n} screens read still, as a snap the entry names to tick first isn't kept"
                  for gid, n in lacking.items() if n]
    if report.skipped:
        lines += ["", "## Not checked", ""] + [f"- {Path(g).name}: {why}" for g, why in sorted(report.skipped.items())]
    return "\n".join(lines) + "\n"


def regress(scratch: Path, games: Path, catalog: Path, accept: tuple[str, ...] = (), frames: int = FRAMES,
            day: str | None = None, identify=None) -> Report:
    """Keeps new bar snaps, reads every kept one again, writes the report and the baseline. Raises NothingRead, and
    writes neither, when there was no screen to read."""
    from .inbox import write_json
    folder = scratch / "regress"
    kept, skipped = keep(scratch, games, catalog, identify)
    rows = reread(scratch, games, catalog, frames)
    if not rows:
        raise NothingRead(f"no bar screens to read in {folder / KEEP}: is the scratch folder the right one, and there?")
    base_path = folder / BASELINE
    baseline = json.loads(base_path.read_text(encoding="utf-8")) if base_path.is_file() else {}
    report, after = judge(rows, baseline, accept)
    report.kept, report.skipped = kept, skipped
    held_path, held = folder / HELD, {}
    if held_path.is_file():
        held = json.loads(held_path.read_text(encoding="utf-8"))
    held.update({key: row.ocr for row in rows if after[key := f"{row.id}/{row.snap}"].get("held") == row.held})
    write_json(held_path, {key: held[key] for key in sorted(after) if key in held})
    write_json(base_path, dict(sorted(after.items())))
    day = day or dt.date.today().isoformat()
    (folder / f"{day}.md").write_text(markdown(report, day), encoding="utf-8")
    return report


def summary(report: Report) -> str:
    """One line for a notifier: counts and the fallen snaps' names, no text."""
    said = []
    for names, what in (([f"{r.id}/{r.snap}" for r, _ in report.fell], f"fell of {len(report.rows)}"),
                        (report.lost, "aren't read any more")):
        if names:
            more = f" and {len(names) - 20} more" if len(names) > 20 else ""
            said.append(f"{len(names)} bar screens {what}: {', '.join(names[:20])}{more}")
    return "; ".join(said)
