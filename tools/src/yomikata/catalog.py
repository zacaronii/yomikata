"""The catalog on disk: load and validate entries and tables, and build index.json."""

from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass
from pathlib import Path

from jsonschema import Draft202012Validator

from . import cleanup, tbl
from .bundle import BundleError, bundle, header

SCRIPT_ID = re.compile(r"[A-Z0-9][A-Z0-9-]{3,19}")
SCRIPT_NEEDS = ("title", "reads", "version", "build", "no hooks")
DATA_CALL = re.compile(r"""reader\.data\(\s*(["'])([a-z0-9_]{1,16})\1\s*\)""")
# What a script here may not do (docs/script-api.md): stop the game at an instruction, or write its memory.
FORBIDDEN = {re.compile(r"\breader\.hook\b"): "reader.hook: a script here only reads memory",
             re.compile(r"\bmem\.w(8|16|32|64)\b"): "mem.w…: a script never writes the game's memory"}

# What a host says a game's build is, which a script's `build` line has to match whole (docs/script-api.md, "The
# build"): {id} is the game's id. The other platforms give the header's CRC-32.
SHA1, CRC32 = r"[0-9a-f]{40}", r"[0-9a-f]{8}"
BUILDS = {"ps1": (SHA1, "the boot program's SHA-1, 40 hex digits"), "psp": (SHA1, "EBOOT.BIN's SHA-1, 40 hex digits"),
          "ps2": (r"{id}-[0-9a-f]{8}", "<serial>-<crc>, as `yomikata identify` gives it"),
          "gc": (r"{id}-[0-9A-F]{2}", "<id>-<version>"), "wii": (r"{id}-[0-9A-F]{2}", "<id>-<version>"),
          "n64": (r"{id}-[0-9A-F]{2}", "<id>-<version>"), "fds": (r"{id}-[0-9A-F]{2}", "<id>-<revision>"),
          "saturn": (r"{id}-V[0-9]\.[0-9]{3}", "<id>-<version>, V1.000"),
          "dc": (r"{id}-V[0-9]\.[0-9]{3}", "<id>-<version>, V1.000"),
          "md": (r"MD-[0-9A-F]{8}|{id}-[A-Z0-9]{1,2}", "<id>-<revision>")}
# The MIPS registers a hook can name (PSP).
REGISTERS = {"zero", "at", "v0", "v1", "gp", "sp", "fp", "s8", "ra", "k0", "k1", *(f"a{n}" for n in range(4)),
             *(f"t{n}" for n in range(10)), *(f"s{n}" for n in range(8))}

# Entries, and scripts with their data files (docs/script-api.md); tables.
ALLOWED = {"games": {".json", ".lua", ".tbl", ".charset"}, "tables": {".tbl", ".glyphs", ".read"}}


@dataclass
class Problem:
    path: str
    message: str

    def __str__(self) -> str:
        return f"{self.path}: {self.message}"


def entries(root: Path):
    for p in sorted((root / "games").glob("*/*.json")):
        yield p, json.loads(p.read_text(encoding="utf-8"))


def validate(root: Path) -> list[Problem]:
    root = Path(root)
    schema = json.loads((root / "schema" / "entry.schema.json").read_text(encoding="utf-8"))
    validator = Draft202012Validator(schema)
    problems: list[Problem] = []
    seen: dict[str, str] = {}

    # Only entries and tables live in games/ and tables/: no images, executables or script dumps.
    asked = {data for script in scripts(root) for data in script_data(root, script).values()}
    for folder, exts in ALLOWED.items():
        for p in (root / folder).rglob("*"):
            if p in asked:                          # a script's data file, whatever it is called after the id
                continue
            if p.is_file() and p.suffix not in exts and p.name != ".gitkeep":
                problems.append(Problem(str(p.relative_to(root)), f"only {', '.join(sorted(exts))} files belong here"))

    # A script's own table (games/<platform>/<id>.tbl, docs/script-api.md) is its entry's tables one after
    # another, for as long as the entry is kept: they may not drift apart.
    for p in sorted((root / "games").glob("*/*.tbl")):
        entry = p.with_suffix(".json")
        listed = _listed(entry, "tables", str)
        if listed and all((root / t).is_file() for t in listed):
            if p.read_bytes() != b"".join((root / t).read_bytes() for t in listed):
                problems.append(Problem(str(p.relative_to(root)), f"isn't the entry's tables one after another ({', '.join(listed)})"))

    # A script's table for one part of its game (games/<platform>/<id>.<part>) is the catalog's table of that
    # name: tables/<platform>/<id>-<part>.tbl, or a shared tables/…-<part>.tbl.
    for p in sorted(asked):
        if p.suffix == ".tbl" or not p.is_file():
            continue
        part = p.suffix[1:]
        named = [t for t in sorted((root / "tables" / p.parent.name).glob(f"{p.stem}-*.tbl"))
                 if t.stem.lower() == f"{p.stem}-{part}".lower()] + sorted((root / "tables").glob(f"*-{part}.tbl"))
        other = next((t for t in named if t.is_file()), None)
        if other is not None and other.read_bytes() != p.read_bytes():
            problems.append(Problem(str(p.relative_to(root)), f"differs from {other.relative_to(root)}"))

    for p in sorted([*(root / "tables").rglob("*.tbl"), *(root / "games").glob("*/*.tbl"),
                     *(a for a in asked if a.suffix not in (".tbl", ".charset", ".codes", ".places", ".glyphs")
                       and a.is_file())]):
        try:
            tbl.parse(p.read_text(encoding="utf-8"), str(p.relative_to(root)))
        except (tbl.TableError, UnicodeDecodeError) as e:
            problems.append(Problem(str(p.relative_to(root)), str(e)))

    # A script's dictionary of glyph pictures (games/<platform>/<id>.glyphs): a picture's hash as a script works
    # it out (text.hash: 16 hex digits) and the one character it is. A hash is longer than a table's code. A
    # blank picture drawn where a character goes is a space, the ideographic one (U+3000), and is a character too.
    for p in sorted(a for a in asked if a.suffix == ".glyphs" and a.is_file()):
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            if line.strip() and not line.startswith("#") and not re.fullmatch(r"[0-9A-F]{16}=(\S|\u3000)", line):
                problems.append(Problem(str(p.relative_to(root)), f"line {n}: expected 16 hex digits, = and one character"))

    problems += validate_scripts(root)

    for p in sorted((root / "games").glob("*/*.json")):
        rel = str(p.relative_to(root))
        try:
            e = json.loads(p.read_text(encoding="utf-8"))
        except json.JSONDecodeError as err:
            problems.append(Problem(rel, f"not valid JSON: {err}"))
            continue
        wrong = sorted(validator.iter_errors(e), key=lambda x: [str(k) for k in x.path])
        for err in wrong:
            where = "/".join(map(str, err.path)) or "(entry)"
            problems.append(Problem(rel, f"{where}: {err.message}"))
        if not isinstance(e, dict):
            continue
        if p.stem != e.get("id") or p.parent.name != e.get("platform"):
            problems.append(Problem(rel, "file must be games/<platform>/<id>.json"))
        try:
            for message in _further(root, rel, e, seen):
                problems.append(Problem(rel, message))
        except (TypeError, KeyError, AttributeError, ValueError):
            if not wrong:       # a shape the schema refuses, and has said so above, may end these early
                raise
    return problems


def _further(root: Path, rel: str, e: dict, seen: dict[str, str]):
    """What the schema can't say of an entry: its ids (kept in `seen`), files, codes, rules and versions."""
    for i in [e.get("id")] + e.get("aliases", []):
        if i in seen:
            yield f"id {i} is also used by {seen[i]}"
        seen[i] = rel
    for t in e.get("tables", []):
        if not (root / t).is_file():
            yield f"table {t} doesn't exist"
    if e.get("tables") and "unit" not in e:
        yield "tables need a unit (bytes per code)"
    if e.get("encoding") == "table" and not e.get("tables") and e.get("status") != "partial":
        yield "a table encoding needs tables, or status partial"
    listed = {v.get(k) for v in e.get("versions", []) for k in ("exe_sha1", "header_crc32")}
    yield from (*_widths(root, e), *_cleanups(e), *_hooks(e, listed))
    for n, lay in enumerate(e.get("layouts", [])):
        for v in lay.get("versions", []):
            if v not in listed:
                yield f"layouts/{n}: version {v} isn't in the entry's versions"
        sets = lay["tables"].get("sets") if isinstance(lay.get("tables"), dict) else None
        for t in sorted({t for paths in (sets or {}).values() for t in paths}):
            if not (root / t).is_file():
                yield f"layouts/{n}: table {t} doesn't exist"
        if sets and "unit" not in e:
            yield f"layouts/{n}: tables need a unit (bytes per code)"
        texts = [lay.get(k) for k in ("message", "speaker", "choices")]
        if any(isinstance(t, dict) and t.get("charset") == "table" for t in texts) and not (e.get("tables") or sets):
            yield f"layouts/{n}: a table charset needs the entry's tables, or the layout's own"


def _listed(path: Path, field: str, kind: type) -> list:
    """An entry's list of that name, whose members are of `kind`; empty where the entry isn't there or is broken,
    which is said of the entry itself."""
    try:
        listed = json.loads(path.read_text(encoding="utf-8")).get(field)
    except (OSError, ValueError, AttributeError):
        return []
    return listed if isinstance(listed, list) and all(isinstance(x, kind) for x in listed) else []


def _widths(root: Path, e: dict):
    """What is wrong with an entry's codes for a client that cuts memory into them (docs/format.md, "Codes of two
    widths"): `unit` is the shortest code's bytes, and no code begins a longer one."""
    try:
        table = tbl.load([root / t for t in e.get("tables", [])])
    except (OSError, ValueError):
        return                                      # said above
    codes, unit = {*table.chars, *table.end, *table.newline}, e.get("unit")
    if not codes or unit is None:
        return
    widths = sorted({len(c) for c in codes})
    if unit != widths[0]:
        yield f"unit is {unit}, and the tables' shortest code has {widths[0]} bytes"
    for code in sorted(c.hex().upper() for c in codes if any(c[:n] in codes for n in widths if n < len(c))):
        yield f"code {code} begins with another code of the tables: where one ends can't be told"
        break
    for code in e.get("controls", {}):
        if len(code) // 2 not in widths:
            yield f"controls: {code} has {len(code) // 2} bytes, and the tables' codes {' or '.join(map(str, widths))}"
    if len(widths) > 1 and e.get("layouts"):
        yield "a layout reads codes of `unit` bytes, and the tables have longer ones"


def _cleanups(e: dict):
    """The cleanup rules a client can't apply: it would refuse the whole entry (docs/format.md, "Cleanup")."""
    for where, rules in [("cleanup", e.get("cleanup", []))] + [(f"hooks/{n}/cleanup", h.get("cleanup", []))
                                                               for n, h in enumerate(e.get("hooks", []))]:
        for n, rule in enumerate(rules):
            if "remap" in rule:
                for key in rule["remap"]:
                    if len(key) != 1:
                        yield f"{where}/{n}: remap takes single characters, not {key!r}"
                continue
            try:
                pattern = cleanup._compile(rule["regex"])
            except (ValueError, re.error) as err:
                yield f"{where}/{n}: {err}"
                continue
            for group in re.findall(r"\$(\$|[0-9])", rule["replace"]):
                if group != "$" and not 1 <= int(group) <= pattern.groups:
                    yield f"{where}/{n}: the pattern has no group ${group}"


def _hooks(e: dict, listed: set):
    for n, hook in enumerate(e.get("hooks", [])):
        if hook.get("register") not in REGISTERS:
            yield f"hooks/{n}: {hook.get('register')} isn't a register"
        if hook.get("charset") == "table":
            yield f"hooks/{n}: no client reads a hook's text with a table yet"
        for v in hook.get("versions", []):
            if v not in listed:
                yield f"hooks/{n}: version {v} isn't in the entry's versions"


def scripts(root: Path):
    """Each script's source file: games/<platform>/<id>.lua."""
    return sorted(Path(root).glob("games/*/*.lua"))


def script_data(root: Path, path: Path) -> dict[str, Path]:
    """The data files a script, or a module it brings in, asks for by reader.data("name"): name ->
    games/<platform>/<id>.<name>."""
    try:                                            # a module of lib/ may be what asks
        source = bundle(path, root)
    except BundleError:
        source = path.read_text(encoding="utf-8")
    names = sorted({m.group(2) for m in DATA_CALL.finditer(source)})
    return {name: path.with_suffix("." + name) for name in names}


def validate_scripts(root: Path) -> list[Problem]:
    """A script's form: its name, its header lines, that it bundles, that its data files are there, and that it
    asks for nothing a script here may not do. Whether it reads its game is for snapshots to say."""
    from .harness.machine import region_names
    problems = []
    runtime = root / "runtime" / "include" / "yomikata_reader.h"
    level = re.search(r"#define YK_SCRIPT_LEVEL (\d+)", runtime.read_text(encoding="utf-8")) if runtime.is_file() else None
    for path in scripts(root):
        rel = str(path.relative_to(root))
        source = path.read_text(encoding="utf-8")
        if not SCRIPT_ID.fullmatch(path.stem):
            problems.append(Problem(rel, "a script is named after its game's id: games/<platform>/<id>.lua"))
        keys = [key for key, _ in header(source)]
        for key in SCRIPT_NEEDS:
            if key not in keys:
                problems.append(Problem(rel, f"no `-- reader: {key}` line"))
        if script_level(header(source)) == 0:
            problems.append(Problem(rel, "`-- reader: runtime` takes a whole number from 1"))
        if level and script_level(header(source)) > int(level[1]):
            problems.append(Problem(rel, f"needs reader runtime {script_level(header(source))}, and there is {level[1]}"))
        problems += [Problem(rel, m) for m in _builds(path, [rest for key, rest in header(source) if key == "build"])]
        regions = region_names(path.parent.name)
        for name in sorted(_needs(header(source)) - regions):
            problems.append(Problem(rel, f"needs {name}: the regions are {', '.join(sorted(regions))}"))
        for pattern, why in FORBIDDEN.items():
            if pattern.search(source):
                problems.append(Problem(rel, why))
        try:
            bundle(path, root)
        except BundleError as e:
            problems.append(Problem(rel, str(e)))
        for name, data in script_data(root, path).items():
            if not data.is_file():
                problems.append(Problem(rel, f"reader.data(\"{name}\") needs {data.relative_to(root)}"))
    return problems


def _needs(lines: list[tuple[str, str]]) -> set[str]:
    return {word for key, rest in lines if key == "needs" for word in rest.replace(",", " ").split()}


def _builds(path: Path, builds: list[str]):
    """The `build` lines no host would ever match, so that the script would never run."""
    platform, gid = path.parent.name, path.stem
    form, say = BUILDS.get(platform, (CRC32, "the header's CRC-32, 8 hex digits"))
    kind = "exe_sha1" if form == SHA1 else "header_crc32" if form == CRC32 else None
    hashes = {v[kind] for v in _listed(path.with_suffix(".json"), "versions", dict) if isinstance(v.get(kind), str)} if kind else set()
    for build in builds:
        if form == SHA1 and build == gid and not hashes:
            continue                                # the program's hash isn't known: the script's own check decides
        if not re.fullmatch(form.replace("{id}", re.escape(gid)), build):
            yield f"build {build}: on {platform} a build is {say}"
        elif hashes and build not in hashes:
            yield f"build {build} isn't in the entry's versions"


def script_level(lines: list[tuple[str, str]]) -> int:
    """The reader runtime level a script needs: its `-- reader: runtime <n>` line, 1 without one."""
    said = next((rest for key, rest in lines if key == "runtime"), "1")
    return int(said) if said.isdigit() and int(said) >= 1 else 0


def build_scripts(root: Path) -> dict[str, str]:
    """What is published of the scripts: scripts/<platform>/<id>.lua -> the script with its modules in it."""
    root = Path(root)
    return {f"scripts/{p.parent.name}/{p.name}": bundle(p, root) for p in scripts(root)}


def build_index(root: Path) -> dict:
    """id (and alias) -> entry path and SHA-256, so clients fetch one small file first and refetch only changes. A
    script is listed under an alias too where the alias's disc has the same boot program, or the script has a
    build line for the alias's own."""
    root = Path(root)
    out: dict[str, dict] = {}
    aliases: dict[str, dict] = {}
    same: dict[str, list[str]] = {}
    alias_programs: dict[str, dict[str, set[str]]] = {}
    for p, e in entries(root):
        rec = {"path": str(p.relative_to(root)), "sha256": hashlib.sha256(p.read_bytes()).hexdigest(),
               "platform": e["platform"], "encoding": e["encoding"], "status": e["status"]}
        tables = [t for t in e.get("tables", []) if (root / t).is_file()]
        if tables:                                  # a table can change and its entry not
            rec["tables"] = {t: hashlib.sha256((root / t).read_bytes()).hexdigest() for t in tables}
        programs = {a: {v["exe_sha1"] for v in e.get("versions", []) if v.get("exe_sha1") and v.get("id", e["id"]) == a}
                    for a in (e["id"], *e.get("aliases", []))}
        same[e["id"]] = [a for a in e.get("aliases", []) if programs[a] & programs[e["id"]]]
        alias_programs[e["id"]] = {a: programs[a] for a in e.get("aliases", [])}
        out[e["id"]] = rec
        for a in e.get("aliases", []):
            aliases.setdefault(a, {**rec, "alias_of": e["id"]})
    for a, rec in aliases.items():                    # a main id always wins over another entry's alias
        out.setdefault(a, rec)
    index = {"format": 1, "entries": dict(sorted(out.items()))}
    listed = {}
    for path in scripts(root):
        published = f"scripts/{path.parent.name}/{path.name}"
        lines = header(path.read_text(encoding="utf-8"))
        first = lambda key: next((rest for k, rest in lines if k == key), "")        # noqa: E731
        listed[path.stem] = {
            "path": published, "sha256": hashlib.sha256(bundle(path, root).encode("utf-8")).hexdigest(),
            "platform": path.parent.name, "runtime": script_level(lines),
            "title": first("title"), "reads": first("reads"),
            "builds": [rest for k, rest in lines if k == "build"],
            "needs": sorted(_needs(lines)),
            "data": {name: {"path": str(data.relative_to(root)), "sha256": hashlib.sha256(data.read_bytes()).hexdigest()}
                     for name, data in script_data(root, path).items() if data.is_file()}}
    for gid in list(listed):
        for a in same.get(gid, []):
            rec = listed[gid]
            builds = [a + b[len(gid):] if b.startswith(gid + "-") else b for b in rec["builds"]]
            listed.setdefault(a, {**rec, "builds": builds, "alias_of": gid})
        for a, own in alias_programs.get(gid, {}).items():      # another program, a build line checked for it
            if own & set(listed[gid]["builds"]):
                listed.setdefault(a, {**listed[gid], "alias_of": gid})
    if listed:
        index["scripts"] = dict(sorted(listed.items()))
    return index


def stale(root: Path) -> list[str]:
    """What `yomikata index` would change: index.json, and published scripts that differ, are missing or are left
    over from a script that is gone."""
    root = Path(root)
    out = []
    current = (root / "index.json").read_text(encoding="utf-8") if (root / "index.json").exists() else ""
    if current != json.dumps(build_index(root), ensure_ascii=False, indent=1) + "\n":
        out.append("index.json")
    wanted = build_scripts(root)
    for rel, text in wanted.items():
        path = root / rel
        if not path.is_file() or path.read_text(encoding="utf-8") != text:
            out.append(rel)
    out += [str(p.relative_to(root)) for p in sorted(root.glob("scripts/*/*")) if str(p.relative_to(root)) not in wanted]
    return out


def write_index(root: Path) -> bool:
    """Write index.json; True if it changed."""
    root = Path(root)
    changed = bool(stale(root))
    path = root / "index.json"
    path.write_text(json.dumps(build_index(root), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    wanted = build_scripts(root)
    for rel, text in wanted.items():
        (root / rel).parent.mkdir(parents=True, exist_ok=True)
        (root / rel).write_text(text, encoding="utf-8")
    for left in root.glob("scripts/*/*"):               # a script that is gone takes its published file with it
        if str(left.relative_to(root)) not in wanted:
            left.unlink()
    return changed
