"""A disc of a set whose program differs from the first disc's gets the set's script in the index when the script
has a `build` line for that disc's program (checked to fit it), and not without one. No game text."""

import json
import shutil
from pathlib import Path

import pytest

from yomikata import catalog

ROOT = Path(__file__).resolve().parents[2]
NAME = "games/ps1/SLPS-01160"


@pytest.fixture
def copy(tmp_path):
    for folder in ("lib", "schema", "tables"):
        shutil.copytree(ROOT / folder, tmp_path / folder)
    (tmp_path / NAME).parent.mkdir(parents=True)
    for path in (ROOT / NAME).parent.glob(Path(NAME).name + ".*"):
        shutil.copy(path, tmp_path / "games/ps1")
    entry = json.loads((tmp_path / f"{NAME}.json").read_text(encoding="utf-8"))
    first, other = (v["exe_sha1"] for v in entry["versions"][:2])
    script = tmp_path / f"{NAME}.lua"
    lines = [line for line in script.read_text(encoding="utf-8").split("\n") if line != f"-- reader: build {other}"]
    script.write_text("\n".join(lines), encoding="utf-8")
    return tmp_path, first, other


def test_no_build_line_for_the_other_disc(copy):
    root, first, other = copy
    assert "SLPS-01161" not in catalog.build_index(root)["scripts"]


def test_a_build_line_for_the_other_disc(copy):
    root, first, other = copy
    script = root / f"{NAME}.lua"
    text = script.read_text(encoding="utf-8")
    script.write_text(text.replace(f"-- reader: build {first}\n", f"-- reader: build {first}\n-- reader: build {other}\n"),
                      encoding="utf-8")
    listed = catalog.build_index(root)["scripts"]
    assert listed["SLPS-01161"]["alias_of"] == "SLPS-01160"
    assert listed["SLPS-01161"]["path"] == listed["SLPS-01160"]["path"]
    assert other in listed["SLPS-01161"]["builds"]
