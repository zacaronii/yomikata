"""The nightly regression check (`yomikata regress`, docs/regress.md): every merged entry's bar screens read again
with the catalog's current script, against what they read before.

A bar screen is a harness snap whose .json has rows read off its picture (`ocr`, from snap_lines). They are kept
apart from the harness's snaps, in scratch's regress/keep/<id>/, whole, so that a snap written later under the
same name (or a scratch folder cleared) can't take a bar away: the harness never writes there. Each night the
kept snaps are read again offline, as `compare` with `reread` reads them (the script ticked over the still snap,
its regions beside it, the cartridge from the game's file where the platform has one), and each one's agreement
with the rows read off its picture, and its text's hash, are held against a baseline (regress/baseline.json):
the first reading of each. Only names, numbers and hashes are written: never the game's text.

Where a screen's rows come from is in its .json (`ocr_source`). Only rows read blind, by a reader who saw the picture
and not the script's text, say whether the script is right. Rows typed by whoever wrote the script, copied from what
it said, or of unknown source (every bar from before this was kept) say only that it reads as it did: the report
counts those screens as unchanged, never as correct.

A screen that agreed (AGREE or more) and no longer does, or a script that no longer loads over a snap, is a
fall: the report says which and the exit status is 1. A reading that changed but agrees as well as before or
better is noted and becomes the baseline; a fall stays out of it until it is accepted (`--accept <id>`)."""

from __future__ import annotations

import datetime as dt
import json
import shutil
from dataclasses import dataclass, field
from pathlib import Path

from . import snapfile
from .check import agreement
from .romfont import text_hash

AGREE = 0.8
FRAMES = 300                 # ticks over each snap: some scripts wait past 150 for the page to stand (docs/regress.md)
KEEP, BASELINE, IDS = "keep", "baseline.json", "ids.json"
# Why a screen's blind rows hold text the script doesn't say (`ocr_beside`'s cause), as far as it is known.
CAUSES = ("older lines still in the window", "marks only", "not known")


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


@dataclass
class Report:
    rows: list[Row] = field(default_factory=list)
    fell: list[tuple[Row, dict]] = field(default_factory=list)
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
        return bool(self.fell)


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


def asked(entry: Path) -> tuple[bool, list[str]]:
    """How an entry asks for its bar screens to be read (its `regress`): by sequence; or after another, with the
    two bar snaps it names, for a script that takes the page already up when it starts as said."""
    try:
        how = json.loads(entry.read_text(encoding="utf-8")).get("regress")
    except (OSError, ValueError):
        return False, []
    return how == "sequence", list(how.get("after_another") or []) if isinstance(how, dict) else []


def nothing_on(entry: Path) -> dict[str, str]:
    """The bar snaps an entry says there is nothing to read on (`regress`'s nothing_to_read), each with why."""
    try:
        how = json.loads(entry.read_text(encoding="utf-8")).get("regress")
    except (OSError, ValueError):
        return {}
    return dict(how.get("nothing_to_read") or {}) if isinstance(how, dict) else {}


def _script(catalog: Path, release) -> Path | None:
    path = catalog / "games" / release.platform / f"{release.id}.lua"
    return path if path.is_file() else None


def keep(scratch: Path, games: Path, catalog: Path, identify=None) -> tuple[int, dict[str, str]]:
    """Copies the bar snaps of every game the catalog has a script for into regress/keep/<id>/, whole (a snap kept
    as a difference from another is written out in full), with its .json and regions. One already kept is left
    as it is. Gives how many were copied, and the games not checked, with why."""
    from .identify import identify as identify_game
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
    ids_path.write_text(json.dumps(ids, ensure_ascii=False, indent=1), encoding="utf-8")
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
    rows = []
    for into in sorted(p for p in (folder / KEEP).glob("*") if p.is_dir()):
        gid = into.name
        if gid not in by_id:
            continue
        game, platform = by_id[gid]
        script = catalog / "games" / platform / f"{gid}.lua"
        stems = sorted(p.name[:-len(".json")] for p in into.glob("*.json") if "-seq-" not in p.name)
        sequence_entry, others = asked(script.with_suffix(".json"))
        nothing = nothing_on(script.with_suffix(".json"))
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
            rows.append(Row(gid, stem, None if reading.error else round(agreement(said, meta.get("ocr") or []), 2),
                            text_hash(said.encode("utf-8")), len(said), reading.error, how,
                            meta.get("ocr_source") or "unknown",
                            round(agreement(said, beside.get("rows") or []), 2) if beside else None,
                            (beside.get("cause") if beside.get("cause") in CAUSES else CAUSES[-1]) if beside else "",
                            first.get(stem, ""), nothing.get(stem, "")))
    return rows


def judge(rows: list[Row], baseline: dict, accept: tuple[str, ...] = ()) -> tuple[Report, dict]:
    """The rows against the baseline: what fell, what changed, what is new; and the baseline to keep."""
    report, out = Report(rows=rows), dict(baseline)
    for row in rows:
        key = f"{row.id}/{row.snap}"
        now = {"agreement": row.agreement, "hash": row.hash, "length": row.length}
        before = baseline.get(key)
        if before is None:
            report.new.append(row)
            out[key] = now
            continue
        was = before.get("agreement")
        fell = row.agreement is None and was is not None or \
            (was is not None and was >= AGREE and (row.agreement is None or row.agreement < AGREE))
        if fell and row.id not in accept:
            report.fell.append((row, before))
            continue
        if row.hash != before.get("hash") or row.agreement != was:
            report.changed.append((row, before))
        out[key] = now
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
             f"{len(report.changed)} changed, {len(report.new)} new; {report.kept} snaps newly kept. "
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
    for title, items in (("Fell", report.fell), ("Changed", report.changed)):
        if items:
            lines += ["", f"## {title}", ""]
            for row, before in items:
                now = "didn't load" if row.agreement is None else f"{row.agreement:.2f}"
                lines.append(f"- {row.id} {row.snap}: {before.get('agreement')} -> {now}"
                             f"{', text changed' if row.hash != before.get('hash') else ''}")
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
    """Keeps new bar snaps, reads every kept one again, writes the report and the baseline."""
    folder = scratch / "regress"
    kept, skipped = keep(scratch, games, catalog, identify)
    rows = reread(scratch, games, catalog, frames)
    base_path = folder / BASELINE
    baseline = json.loads(base_path.read_text(encoding="utf-8")) if base_path.is_file() else {}
    report, after = judge(rows, baseline, accept)
    report.kept, report.skipped = kept, skipped
    base_path.write_text(json.dumps(after, indent=1, sort_keys=True), encoding="utf-8")
    day = day or dt.date.today().isoformat()
    (folder / f"{day}.md").write_text(markdown(report, day), encoding="utf-8")
    return report


def summary(report: Report) -> str:
    """One line for a notifier: counts and the fallen snaps' names, no text."""
    names = ", ".join(f"{r.id}/{r.snap}" for r, _ in report.fell[:20])
    more = f" and {len(report.fell) - 20} more" if len(report.fell) > 20 else ""
    return f"{len(report.fell)} bar screens fell of {len(report.rows)}: {names}{more}"
